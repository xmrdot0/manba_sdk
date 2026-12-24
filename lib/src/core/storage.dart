import 'dart:convert';
import 'dart:io';

import 'log.dart';

/// The little the SDK has to remember between app launches.
abstract interface class ManbaStorage {
  String? read(String key);

  /// A null [value] removes the key. Later reads see the change immediately.
  void write(String key, String? value);
}

abstract final class StorageKeys {
  static const anonIdKey = 'anonId';
  static const identityKey = 'identity';
  static const deviceIdKey = 'deviceId';
  static const optOutKey = 'optOut'; // 'all' or 'system'
  static const statsKey = 'stats';
  static const installKey = 'install';
}

/// One small JSON file, in a folder the phone never backs up.
///
/// Nabd and Adasa use shared_preferences, which a backup copies to the user's
/// next phone. Here that would make a new install look like an old one, and it
/// would never be counted.
class FileStorage implements ManbaStorage {
  FileStorage._(this._file, this._values);

  factory FileStorage.open(Directory folder) {
    folder.createSync(recursive: true);
    final file = File('${folder.path}/state.json');
    var values = <String, String>{};
    try {
      if (file.existsSync()) {
        values = Map<String, String>.from(
          jsonDecode(file.readAsStringSync()) as Map,
        );
      }
    } catch (error) {
      manbaLog('Saved state could not be read, starting over: $error');
    }
    return FileStorage._(file, values);
  }

  final File _file;
  final Map<String, String> _values;

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String? value) {
    if (_values[key] == value) return;
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    try {
      // Renamed into place, so a crash halfway never leaves half a file.
      File('${_file.path}.tmp')
        ..writeAsStringSync(jsonEncode(_values), flush: true)
        ..renameSync(_file.path);
    } catch (error) {
      manbaLog('State could not be saved: $error');
    }
  }
}
