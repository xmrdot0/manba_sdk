import '../core/region.dart';
import 'manba_backend.dart';
import 'firebase/connect.dart';

typedef ManbaConnector =
    Future<ManbaConnection?> Function({
      required String accountId,
      required String token,
      required ManbaRegion region,
    });

/// Connects to the server Manba uses. This is the only place that chooses it:
/// to replace Firebase, write another [ManbaConnection] and return it here.
///
/// Null, after saying why, when nothing can be recorded on this device.
Future<ManbaConnection?> connectBackend({
  required String accountId,
  required String token, // Not checked by Firebase.
  required ManbaRegion region, // Firebase has one location.
}) => connectFirebase(accountId: accountId);
