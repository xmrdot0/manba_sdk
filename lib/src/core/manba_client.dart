import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../attribution/attribution.dart';
import '../backend/manba_backend.dart';
import 'device_info.dart';
import 'ids.dart';
import 'local_state.dart';
import 'log.dart';
import 'record.dart';
import 'storage.dart';
import 'validation.dart';

/// A visit ends after this long without activity. The same rule as Nabd.
const sessionTimeout = Duration(minutes: 20);

/// Who the user is, which visit this is, and what gets sent. The same rules
/// as Nabd's client, so the two can share one core in phase 1.
///
/// Knows nothing about Firebase, or how an install's source is decided.
class ManbaClient {
  ManbaClient({
    required this._backend,
    required this._storage,
    required this.accountId,
    required this.device,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _identity = _storage.read(StorageKeys.identityKey);
    _anonId = _storage.read(StorageKeys.anonIdKey) ?? _newAnonId();
    _deviceId = _storage.read(StorageKeys.deviceIdKey) ?? _newDeviceId();
    _optOut = _storage.read(StorageKeys.optOutKey);
    _state = ManbaLocalState(_storage);
  }

  final ManbaBackend _backend;
  final ManbaStorage _storage;
  final DateTime Function() _clock;
  final String accountId;
  final ManbaDeviceInfo device;

  late String _anonId;
  late final String _deviceId;
  late final ManbaLocalState _state;
  String? _identity;

  /// null: sending. 'all': nothing is recorded. 'system': only events the SDK
  /// makes itself (app launched and the like) are recorded.
  String? _optOut;
  String? _sessionId;
  DateTime? _lastTouchSaved;

  /// Put on every event recorded after the install's source is decided.
  ManbaAttribution? attribution;

  String get anonId => _anonId;
  String get deviceId => _deviceId;
  String? get identity => _identity;
  String? get sessionId => _sessionId;

  /// 1 for the first visit on this install, 2 for the next...
  int get visitNumber => _state.visits;
  bool get isOptedOut => _optOut != null;

  /// Identifies the user. [profile] must contain `Identity`.
  void onUserLogin(Map<String, Object?> profile) {
    final identity = parseIdentity(profile['Identity']);
    if (identity == null) {
      // Without it, this data could be attached to the wrong person.
      manbaLog('onUserLogin ignored: "Identity" is missing or invalid.');
      return;
    }
    // Another account on the same device must not inherit the history.
    if (_identity != null && _identity != identity) _anonId = _newAnonId();
    _identity = identity;
    _storage.write(StorageKeys.identityKey, identity);

    final props = cleanProperties(
      Map.of(profile)..remove('Identity'),
      maxCount: maxProfileProperties,
      allowLists: true,
    );
    _send(ManbaRecordType.login, props: props);
  }

  /// Sets properties on the profile without signing in anyone.
  void profileSet(Map<String, Object?> values) {
    final props = cleanProperties(
      Map.of(values)..remove('Identity'),
      maxCount: maxProfileProperties,
      allowLists: true,
    );
    if (props.isEmpty) return;
    _send(ManbaRecordType.profile, props: props);
  }

  /// Records something the user did.
  void recordEvent(String name, [Map<String, Object?> properties = const {}]) {
    if (!isValidEventName(name)) {
      manbaLog('Event "$name" dropped: invalid name.');
      return;
    }
    _send(
      ManbaRecordType.event,
      name: name,
      props: cleanProperties(properties, maxCount: maxEventProperties),
    );
  }

  /// A purchase: [details] for the whole order, [items] for what was in it.
  /// One with a `Charged ID` is stored once, however often it is recorded.
  void recordChargedEvent(
    Map<String, Object?> details,
    List<Map<String, Object?>> items,
  ) {
    final props = cleanProperties(details, maxCount: maxEventProperties);
    final amount = props['Amount'];
    final currency = props['Currency'];
    if (amount is! num ||
        amount < 0 ||
        currency is! String ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      manbaLog(
        'This purchase will not count as revenue: "Amount" must be a number '
        'and "Currency" a code such as SAR.',
      );
    }
    final chargedId = props[chargedIdKey]?.toString().trim() ?? '';
    if (chargedId.isEmpty) {
      manbaLog(
        'Add a "$chargedIdKey" so this purchase is never counted twice.',
      );
    }
    _send(
      ManbaRecordType.event,
      id: chargedId.isEmpty ? null : _purchaseId(chargedId),
      name: chargedEventName,
      props: props,
      items: cleanItems(items),
    );
  }

  /// False when [screenName] cannot be used.
  bool recordScreenView(String screenName) {
    final name = screenName.trim();
    if (name.isEmpty || name.length > maxNameLength) {
      manbaLog('Screen view dropped: invalid name.');
      return false;
    }
    _send(
      ManbaRecordType.event,
      name: screenViewedEventName,
      props: {'Screen Name': name},
    );
    return true;
  }

  /// An event the SDK makes itself, such as the install.
  void recordSdkEvent(
    String name, [
    Map<String, Object?> properties = const {},
  ]) {
    _send(
      ManbaRecordType.event,
      name: name,
      props: cleanProperties(properties, maxCount: maxEventProperties),
      system: true,
    );
  }

  /// Later events go to a new anonymous profile.
  void logout() {
    if (_identity == null) return;
    _identity = null;
    _storage.write(StorageKeys.identityKey, null);
    _anonId = _newAnonId();
  }

  /// Stops sending. With [allowSystemEvents], events the SDK makes itself,
  /// such as the app being launched, still go out.
  void setOptOut(bool optOut, [bool allowSystemEvents = false]) {
    _optOut = optOut ? (allowSystemEvents ? 'system' : 'all') : null;
    _storage.write(StorageKeys.optOutKey, _optOut);
  }

  void setOffline(bool offline) => _backend.setOffline(offline);

  // ---- Visits

  /// Call once per app launch.
  void start() {
    _state.countLaunch();
    touch();
  }

  /// Call when the app comes back to the foreground. A visit that has been
  /// idle for [sessionTimeout] ends and a new one starts.
  void touch() {
    final now = _clock();
    final last = _state.lastActivity;
    if (_sessionId == null ||
        last == null ||
        now.difference(last) > sessionTimeout) {
      final id = randomHex();
      _sessionId = id;
      _state.startVisit(now);
      _send(ManbaRecordType.event, name: appLaunchedEventName, system: true);
    } else {
      _state.touch(now);
    }
    _lastTouchSaved = now;
  }

  void _send(
    ManbaRecordType type, {
    String? id,
    String? name,
    Map<String, Object> props = const {},
    List<Map<String, Object>>? items,
    bool system = false,
  }) {
    if (_optOut == 'all' || (_optOut == 'system' && !system)) {
      manbaDebug('Not recorded: opted out.');
      return;
    }
    final now = _clock();
    // Activity keeps the visit alive. Saved at most once a minute.
    final saved = _lastTouchSaved;
    if (saved == null || now.difference(saved) > const Duration(minutes: 1)) {
      _state.touch(now);
      _lastTouchSaved = now;
    }
    manbaDebug('Recording ${name ?? type.name}.');
    _backend.send(
      ManbaRecord(
        id: id ?? randomHex(),
        type: type,
        name: name,
        ts: now.toUtc(),
        anonId: _anonId,
        deviceId: _deviceId,
        device: device,
        identity: _identity,
        props: props,
        items: items,
        session: _sessionId,
        attribution: attribution,
      ),
    );
  }

  /// The same purchase always gets the same record ID, and a server stores a
  /// record once. Holds the account: two apps can each have an order 42.
  String _purchaseId(String chargedId) => sha256
      .convert(utf8.encode('$accountId\n$chargedId'))
      .toString()
      .substring(0, 32);

  String _newAnonId() {
    final id = 'a-${randomHex()}';
    _storage.write(StorageKeys.anonIdKey, id);
    return id;
  }

  String _newDeviceId() {
    final id = 'd-${randomHex()}';
    _storage.write(StorageKeys.deviceIdKey, id);
    return id;
  }
}
