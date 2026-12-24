import '../attribution/attribution.dart';
import 'device_info.dart';

/// The same types as Nabd's records.
enum ManbaRecordType { event, login, profile }

/// One thing to send to the backend, independent of which backend it is.
/// Nabd's record, plus the source of the install it came from.
class ManbaRecord {
  const ManbaRecord({
    required this.id,
    required this.type,
    required this.ts,
    required this.anonId,
    required this.deviceId,
    required this.device,
    this.identity,
    this.name,
    this.props = const {},
    this.items,
    this.session,
    this.attribution,
  });

  /// Unique, so that a retried send is not counted twice.
  final String id;
  final ManbaRecordType type;
  final DateTime ts;

  /// `a-` and 32 hex. New after logout or a change of user.
  final String anonId;

  /// Random, made on first launch and kept until the app is uninstalled.
  final String deviceId;
  final ManbaDeviceInfo device;
  final String? identity;

  /// Event name. Set only for [ManbaRecordType.event].
  final String? name;

  /// Event properties, or profile fields for a login or profile change.
  final Map<String, Object> props;

  /// What was bought, for the "Charged" event.
  final List<Map<String, Object>>? items;

  /// Random ID of the app session (visit) this happened in.
  final String? session;

  /// Where this install came from, once that is decided.
  final ManbaAttribution? attribution;
}
