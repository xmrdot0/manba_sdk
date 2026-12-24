import 'dart:async';
import 'dart:convert';

import '../backend/manba_backend.dart';
import '../core/log.dart';
import '../core/manba_client.dart';
import '../core/storage.dart';
import '../core/validation.dart';
import 'attribution.dart';
import 'decision.dart';
import 'native.dart';

/// A deferred link that takes longer than this is dropped: the user is
/// already doing something, and must not be thrown to another screen.
const deferredLinkPatience = Duration(seconds: 10);

/// After this long without evidence, the install is called organic.
const _evidencePatience = Duration(hours: 24);

const _retryDelays = [
  Duration(seconds: 5),
  Duration(seconds: 30),
  Duration(minutes: 2),
];

/// Finds out where this install came from: once, on the first open, or as
/// soon after as the phone is online.
class Attributor {
  Attributor({
    required this._client,
    required this._storage,
    required this._store,
    required this._native,
    required this._onAttribution,
    required this._onDeepLink,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _load();
  }

  final ManbaClient _client;
  final ManbaStorage _storage;
  final ManbaAttributionStore _store;
  final ManbaNative _native;
  final void Function(ManbaAttribution) _onAttribution;
  final void Function(ManbaDeepLink) _onDeepLink;
  final DateTime Function() _clock;

  late final DateTime _startedAt = _clock();
  DateTime? _installedAt;
  ManbaAttribution? _current;

  /// Who used the phone at the first open: a later logout changes the client's.
  late String _anonId = _client.anonId;

  /// Whether the server has the decision. Until it does, every launch sends it
  /// again: once, so that a server that refuses it is not flooded.
  bool _isStored = false;
  bool _isSent = false;
  bool _busy = false;
  int _retries = 0;
  Timer? _timer;

  /// Null until the first open has been noted.
  ManbaAttribution? get current => _current;

  /// Call at launch and whenever the app comes back. Never throws.
  Future<void> run() async {
    _startedAt; // Starts the clock for a deferred link.
    if (_busy || _client.isOptedOut) return;
    if (_current?.isFinal ?? false) return _sendAgain();
    _busy = true;
    _timer?.cancel();
    try {
      await _resolve();
    } catch (error) {
      manbaLog('Could not decide where this install came from: $error');
    } finally {
      _busy = false;
    }
    if (!(_current?.isFinal ?? false) && _retries < _retryDelays.length) {
      _timer = Timer(_retryDelays[_retries++], run);
    }
  }

  void dispose() => _timer?.cancel();

  Future<void> _sendAgain() async {
    if (_isStored || _isSent) return;
    _isSent = true;
    try {
      _send(await _native.installEvidence());
    } catch (error) {
      manbaLog('The install could not be sent again: $error');
    }
  }

  /// Not awaited: offline it completes only once the phone is back online.
  void _send(InstallEvidence evidence) {
    _isSent = true;
    unawaited(
      _store.saveInstall(_install(_current!, evidence)).then((stored) {
        if (!stored) return;
        _isStored = true;
        _save();
      }),
    );
  }

  Future<void> _resolve() async {
    final first = _installedAt == null;
    final installedAt = _installedAt ??= _toMs(_clock());
    if (first) {
      _current = const ManbaAttribution(status: ManbaInstallStatus.pending);
      _save();
    }

    final evidence = await _native.installEvidence();
    // Asked on the first open only: an update that arrives while the decision
    // is still pending must not make a new install look like an old one.
    if (first && evidence.alreadyInstalled) {
      // Counting these would show every old user as a new install on the day
      // the app adds Manba.
      _finish(
        const ManbaAttribution(
          status: ManbaInstallStatus.existing,
          reason: ManbaReason.alreadyInstalled,
        ),
        evidence,
      );
      return;
    }
    if (first) {
      _client.recordSdkEvent(appInstalledEventName);
      unawaited(_store.saveInstall(_install(_current!, evidence)));
    }

    final (decision, deepPath) = await _decide(evidence, installedAt);
    if (_client.isOptedOut) return; // While waiting for an answer.
    if (decision != null) {
      _finish(decision, evidence, deepPath: deepPath);
    } else if (_clock().difference(installedAt) > _evidencePatience) {
      _finish(
        ManbaAttribution(
          status: ManbaInstallStatus.organic,
          reason: clickIdFromReferrer(evidence.referrer) == null
              ? ManbaReason.noEvidence
              : ManbaReason.clickNotFound,
        ),
        evidence,
      );
    }
  }

  /// A null decision means "not yet".
  Future<(ManbaAttribution?, String?)> _decide(
    InstallEvidence evidence,
    DateTime installedAt,
  ) async {
    if (evidence.unavailable) return (null, null);
    if (evidence.appleToken case final token?) {
      final answer = await _native.appleAdsAnswer(token);
      return (answer == null ? null : decideByAppleAds(answer), null);
    }
    final clickId = clickIdFromReferrer(evidence.referrer);
    if (clickId == null) {
      return (
        const ManbaAttribution(
          status: ManbaInstallStatus.organic,
          reason: ManbaReason.noClick,
        ),
        null,
      );
    }
    // Missing can also mean the click is still on its way to the server.
    final click = await _store.fetchClick(clickId);
    if (click == null) return (null, null);
    final decision = decideByClick(
      click: click,
      accountId: _client.accountId,
      installedAt: installedAt,
      downloadBeganAt: evidence.downloadBeganAt,
    );
    return (decision, decision.isAttributed ? click.deepPath : null);
  }

  void _finish(
    ManbaAttribution decision,
    InstallEvidence evidence, {
    String? deepPath,
  }) {
    _current = decision;
    _save();
    _client.attribution = decision;
    _send(evidence);
    manbaDebug(
      'This install is ${decision.status.name}'
      '${decision.network == null ? '' : ', from ${decision.network}'}'
      '${decision.reason == null ? '' : ' (${decision.reason})'}.',
    );
    if (decision.isAttributed) {
      _client.recordSdkEvent(installAttributedEventName, {
        'Network': ?decision.network,
        'Campaign': ?decision.campaign,
        'Ad Group': ?decision.adgroup,
        'Creative': ?decision.creative,
        'Match Type': ?decision.matchType,
      });
    }
    _onAttribution(decision);

    if (deepPath == null) return;
    if (_clock().difference(_startedAt) > deferredLinkPatience) {
      manbaLog('The deferred link came too late, so it was not opened.');
      return;
    }
    openLink(
      ManbaDeepLink(path: deepPath, isDeferred: true, linkId: decision.linkId),
    );
  }

  /// Hands a link to the app and records it.
  void openLink(ManbaDeepLink link) {
    _client.recordSdkEvent(deepLinkOpenedEventName, {
      'Path': link.path,
      'Deferred': link.isDeferred,
      'Link': ?link.linkId,
    });
    _onDeepLink(link);
  }

  ManbaInstall _install(ManbaAttribution decision, InstallEvidence evidence) =>
      ManbaInstall(
        id: _client.deviceId,
        anonId: _anonId,
        installedAt: _installedAt!,
        device: _client.device,
        attribution: decision,
        downloadBeganAt: evidence.downloadBeganAt,
        referrer: evidence.referrer,
        rulesVersion: attributionRulesVersion,
      );

  void _load() {
    try {
      final saved = _storage.read(StorageKeys.installKey);
      if (saved == null) return;
      final json = Map<String, Object?>.from(jsonDecode(saved) as Map);
      final attribution = ManbaAttribution.fromJson(
        Map<String, Object?>.from(json['attribution']! as Map),
      );
      _installedAt = DateTime.fromMillisecondsSinceEpoch(
        json['installedAt']! as int,
        isUtc: true,
      );
      _current = attribution;
      _isStored = json['isStored'] == true;
      if (json['anonId'] case final String anonId) _anonId = anonId;
      if (attribution.isFinal) _client.attribution = attribution;
    } catch (error) {
      manbaLog('The saved install could not be read: $error');
    }
  }

  void _save() => _storage.write(
    StorageKeys.installKey,
    jsonEncode({
      'installedAt': _installedAt!.millisecondsSinceEpoch,
      'attribution': _current!.toJson(),
      'anonId': _anonId,
      'isStored': _isStored,
    }),
  );

  static DateTime _toMs(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
    time.millisecondsSinceEpoch,
    isUtc: true,
  );
}
