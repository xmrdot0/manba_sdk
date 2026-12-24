import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'attribution/attribution.dart';
import 'attribution/attributor.dart';
import 'attribution/decision.dart';
import 'attribution/native.dart';
import 'backend/connect.dart';
import 'backend/manba_backend.dart';
import 'core/device_info.dart';
import 'core/log.dart';
import 'core/manba_client.dart';
import 'core/region.dart';
import 'core/storage.dart';
import 'core/validation.dart';

/// Everything [Manba.init] sets up.
class _Runtime with WidgetsBindingObserver {
  _Runtime(this.client, this.attributor, this.store);

  final ManbaClient client;
  final Attributor attributor;
  final ManbaAttributionStore store;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    try {
      client.touch();
      unawaited(attributor.run());
    } catch (error) {
      manbaLog('resume failed: $error');
    }
  }
}

/// A stream that keeps its last value until someone listens, so an app that
/// starts listening a little late misses nothing.
class _Latest<T extends Object> {
  T? _waiting;
  late final StreamController<T> _controller = StreamController.broadcast(
    onListen: () {
      final value = _waiting;
      _waiting = null;
      if (value != null) scheduleMicrotask(() => add(value));
    },
  );

  Stream<T> get stream => _controller.stream;

  void add(T value) {
    if (_controller.hasListener) {
      _controller.add(value);
    } else {
      _waiting = value;
    }
  }
}

/// Entry point of the SDK.
///
/// No method here ever throws: a problem inside the SDK must not crash the
/// host app. Problems are printed in debug builds.
abstract final class Manba {
  static Future<_Runtime?>? _runtime;
  static _Latest<ManbaAttribution> _attributions = _Latest();
  static _Latest<ManbaDeepLink> _links = _Latest();

  /// Call once, after `WidgetsFlutterBinding.ensureInitialized()`.
  ///
  /// Awaiting it is optional: calls made before it completes run afterwards,
  /// in the order they were made.
  static Future<void> init({
    required String accountId,
    required String token, // Not verified until there is a server (phase 1).
    ManbaRegion region = ManbaRegion.ksa,
  }) => _runtime ??= _connect(accountId, token, region);

  // ---- Where the install came from

  /// Where this install came from. Null before `init`, and `pending` until it
  /// is decided: usually within a second or two of the first open.
  static Future<ManbaAttribution?> getAttribution() =>
      _ask(null, (r) => r.attributor.current);

  /// Fires once in the life of an install, when its source is decided.
  static Stream<ManbaAttribution> get onAttributionChanged =>
      _attributions.stream;

  /// A link asked for a screen: your app opens it. Both a link tapped before
  /// the app was installed ([ManbaDeepLink.isDeferred], Android only) and one
  /// passed to [handleLink]. Listen in one place.
  static Stream<ManbaDeepLink> get onDeepLink => _links.stream;

  /// Call with every link that opened the app, such as those from `app_links`.
  /// True for a Manba link, whose screen then arrives on [onDeepLink]. False
  /// for any other: handle it as you did before.
  static Future<bool> handleLink(Uri uri) async {
    final token = linkTokenFrom(uri);
    if (token == null) return false;
    final runtime = await _ready();
    if (runtime == null) return false;
    try {
      final path = await runtime.store.fetchLinkPath(token);
      if (path == null) return false;
      runtime.attributor.openLink(
        ManbaDeepLink(path: path, isDeferred: false, linkId: token),
      );
      return true;
    } catch (error) {
      manbaLog('The link could not be looked up: $error');
      return false;
    }
  }

  // ---- Who the user is and what they do: the same calls as Nabd

  /// Identifies the user. Call on login and sign-up only.
  ///
  /// [profile] must contain `Identity`, your own ID for this user.
  static Future<void> onUserLogin(Map<String, Object?> profile) {
    final copy = Map.of(profile);
    return _run((r) => r.client.onUserLogin(copy));
  }

  /// Sets properties on the profile without signing in anyone.
  static Future<void> profileSet(Map<String, Object?> properties) {
    final copy = Map.of(properties);
    return _run((r) => r.client.profileSet(copy));
  }

  /// Records something the user did.
  static Future<void> recordEvent(
    String name, [
    Map<String, Object?> properties = const {},
  ]) {
    final copy = Map.of(properties);
    return _run((r) => r.client.recordEvent(name, copy));
  }

  /// Same as [recordEvent].
  static Future<void> logEvent(
    String name, [
    Map<String, Object?> properties = const {},
  ]) => recordEvent(name, properties);

  /// A purchase. [details] describe the whole order, [items] what was in it.
  ///
  /// `Amount` and `Currency` make it count as revenue of the install's source,
  /// and `Charged ID`, your order number, makes it count only once.
  static Future<void> recordChargedEvent(
    Map<String, Object?> details, [
    List<Map<String, Object?>> items = const [],
  ]) {
    final copyDetails = Map.of(details);
    final copyItems = [for (final item in items) Map.of(item)];
    return _run((r) => r.client.recordChargedEvent(copyDetails, copyItems));
  }

  /// Call when the user opens a screen.
  static Future<void> recordScreenView(String screenName) =>
      _run((r) => r.client.recordScreenView(screenName));

  /// Call when the user logs out. Later events go to a new anonymous profile.
  static Future<void> logout() => _run((r) => r.client.logout());

  // ---- Settings

  /// Stops all recording, and finding out where the install came from. With
  /// [allowSystemEvents] the SDK's own events, such as the app being launched,
  /// still go out. Remembered between launches.
  static Future<void> setOptOut(
    bool optOut, [
    bool allowSystemEvents = false,
  ]) => _run((r) {
    r.client.setOptOut(optOut, allowSystemEvents);
    if (!optOut) unawaited(r.attributor.run());
  });

  /// While offline nothing is sent. It is kept on the device and sent once
  /// back online. Not remembered between launches.
  static Future<void> setOffline(bool offline) =>
      _run((r) => r.client.setOffline(offline));

  /// What the SDK prints in debug builds. Release builds never print.
  static void setDebugLevel(ManbaLogLevel level) => manbaLogLevel = level;

  // ---- Tests

  /// Stands in for the real server in tests. Pass null to reset.
  @visibleForTesting
  static ManbaConnector? connectorForTesting;

  @visibleForTesting
  static ManbaStorage? storageForTesting;

  @visibleForTesting
  static ManbaNative? nativeForTesting;

  @visibleForTesting
  static ManbaDeviceInfo? deviceForTesting;

  /// Undoes [init], so a test can call it again.
  @visibleForTesting
  static Future<void> resetForTesting() async {
    final runtime = await _runtime;
    if (runtime != null) {
      runtime.attributor.dispose();
      WidgetsBinding.instance.removeObserver(runtime);
    }
    _runtime = null;
    _attributions = _Latest();
    _links = _Latest();
  }

  // ---- Setting up

  static Future<_Runtime?> _connect(
    String accountId,
    String token,
    ManbaRegion region,
  ) async {
    try {
      if (!isValidAccountId(accountId)) {
        manbaLog(
          'Invalid accountId, so nothing will be recorded. Use 1 to 64 '
          'letters, digits, "-", "_" or ".".',
        );
        return null;
      }
      final connect = connectorForTesting ?? connectBackend;
      final connection = await connect(
        accountId: accountId,
        token: token,
        region: region,
      );
      if (connection == null) return null;
      final native = nativeForTesting ?? const ManbaNative();
      var storage = storageForTesting;
      if (storage == null) {
        final folder = await native.storageDirectory();
        if (folder == null) {
          // Without memory every launch would count as a new install.
          manbaLog('No place to keep state, so nothing will be recorded.');
          return null;
        }
        storage = FileStorage.open(Directory(folder));
      }
      final client = ManbaClient(
        backend: connection.backend,
        storage: storage,
        accountId: accountId,
        device: deviceForTesting ?? await readDeviceInfo(),
      );
      final runtime = _Runtime(
        client,
        Attributor(
          client: client,
          storage: storage,
          store: connection.attribution,
          native: native,
          onAttribution: _attributions.add,
          onDeepLink: _links.add,
        ),
        connection.attribution,
      );
      client.start();
      WidgetsBinding.instance.addObserver(runtime);
      // Not awaited: the app must not wait for the network.
      unawaited(runtime.attributor.run());
      return runtime;
    } catch (error) {
      manbaLog('init failed: $error');
      return null;
    }
  }

  static Future<_Runtime?> _ready() async {
    final pending = _runtime;
    if (pending == null) {
      manbaLog('Call Manba.init() first. This call was ignored.');
      return null;
    }
    return pending;
  }

  static Future<T> _ask<T>(
    T fallback,
    T Function(_Runtime runtime) read,
  ) async {
    try {
      final runtime = await _runtime;
      return runtime == null ? fallback : read(runtime);
    } catch (error) {
      manbaLog('call failed: $error');
      return fallback;
    }
  }

  static Future<void> _run(void Function(_Runtime runtime) action) async {
    final runtime = await _ready();
    if (runtime == null) return;
    try {
      action(runtime);
    } catch (error) {
      manbaLog('call failed: $error');
    }
  }
}
