import 'dart:convert';

import 'storage.dart';

/// Launches and visits of this install, kept as one small JSON value.
class ManbaLocalState {
  ManbaLocalState(this._storage) {
    _stats = _decodeMap(_storage.read(StorageKeys.statsKey));
  }

  final ManbaStorage _storage;
  late final Map<String, Object?> _stats;

  int get launches => (_stats['launches'] as int?) ?? 0;
  int get visits => (_stats['visits'] as int?) ?? 0;
  DateTime? get lastActivity => _time('activity');

  DateTime? _time(String key) {
    final ms = _stats[key];
    return ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  void countLaunch() => _setStats({'launches': launches + 1});

  /// A new visit (session) starts now.
  void startVisit(DateTime now) =>
      _setStats({'visits': visits + 1, 'activity': now.millisecondsSinceEpoch});

  void touch(DateTime now) =>
      _setStats({'activity': now.millisecondsSinceEpoch});

  void _setStats(Map<String, Object?> changes) {
    _stats.addAll(changes);
    _storage.write(StorageKeys.statsKey, jsonEncode(_stats));
  }

  static Map<String, Object?> _decodeMap(String? json) {
    if (json == null) return {};
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? Map<String, Object?>.from(decoded) : {};
    } catch (_) {
      return {};
    }
  }
}
