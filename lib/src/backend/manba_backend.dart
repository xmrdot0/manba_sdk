import '../attribution/attribution.dart';
import '../attribution/decision.dart';
import '../core/device_info.dart';
import '../core/record.dart';

/// Where events go. Phase 0 is Firestore, phase 1 is `POST /v1/batch`.
///
/// The SDK relies on an implementation for all of this:
/// * [send] returns at once and never throws;
/// * a record survives being offline and the app being closed, and is
///   delivered later;
/// * records arrive in the order they were sent;
/// * a record delivered twice is stored once, by its [ManbaRecord.id].
abstract interface class ManbaBackend {
  /// Hands over a record without waiting for the network.
  void send(ManbaRecord record);

  /// While offline, records are kept on the device and sent once back online.
  void setOffline(bool offline);
}

/// An install and what was decided about it.
class ManbaInstall {
  const ManbaInstall({
    required this.id,
    required this.anonId,
    required this.installedAt,
    required this.device,
    required this.attribution,
    required this.rulesVersion,
    this.downloadBeganAt,
    this.referrer,
  });

  /// The `deviceId` on this phone's events.
  final String id;
  final String anonId;

  /// The first open, on the phone's clock.
  final DateTime installedAt;
  final ManbaDeviceInfo device;
  final ManbaAttribution attribution;
  final int rulesVersion;
  final DateTime? downloadBeganAt;
  final String? referrer;
}

/// Clicks, links and installs. In phase 1 `POST /v1/attribution/resolve`
/// takes this over: the server decides, and the SDK only asks.
abstract interface class ManbaAttributionStore {
  /// Null when there is no such click. Throws when it could not be asked.
  Future<ManbaClick?> fetchClick(String id);

  /// The path a link of this app opens, or null when it is not one of its
  /// links or opens no screen. Throws when it could not be asked.
  Future<String?> fetchLinkPath(String token);

  /// Like [ManbaBackend.send]: at once, never throws, survives being offline.
  /// Called with a pending install first, then with the decision. The server
  /// must check the decision itself, and refuse one that is wrong.
  ///
  /// True once the server has it, false when it was refused. Offline it does
  /// not complete. The same decision can be sent again and must be accepted.
  Future<bool> saveInstall(ManbaInstall install);
}

/// What the SDK needs from a server.
class ManbaConnection {
  const ManbaConnection({required this.backend, required this.attribution});

  final ManbaBackend backend;
  final ManbaAttributionStore attribution;
}
