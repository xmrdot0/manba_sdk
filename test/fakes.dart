import 'dart:async';

import 'package:manba_sdk/manba_sdk.dart';
import 'package:manba_sdk/src/attribution/decision.dart';
import 'package:manba_sdk/src/attribution/native.dart';
import 'package:manba_sdk/src/backend/manba_backend.dart';
import 'package:manba_sdk/src/core/device_info.dart';
import 'package:manba_sdk/src/core/record.dart';
import 'package:manba_sdk/src/core/storage.dart';

const account = 'shop';
const clickId = '0123456789abcdef0123456789abcdef';
const clickReferrer = 'manba_click=$clickId&utm_source=TikTok';
const phone = ManbaDeviceInfo(os: 'android', osVersion: '15');

class MemoryStorage implements ManbaStorage {
  final values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  void write(String key, String? value) =>
      value == null ? values.remove(key) : values[key] = value;
}

class FakeBackend implements ManbaBackend {
  final records = <ManbaRecord>[];
  bool offline = false;

  Iterable<String?> get names => records.map((r) => r.name);

  @override
  void send(ManbaRecord record) => records.add(record);

  @override
  void setOffline(bool value) => offline = value;
}

class FakeStore implements ManbaAttributionStore {
  final clicks = <String, ManbaClick>{};
  final paths = <String, String>{};
  final installs = <ManbaInstall>[];
  bool online = true;

  /// Whether the server accepts installs. Null: it never answers.
  bool? accepts = true;

  Iterable<ManbaInstallStatus> get statuses =>
      installs.map((i) => i.attribution.status);

  @override
  Future<ManbaClick?> fetchClick(String id) async {
    if (!online) throw StateError('offline');
    return clicks[id];
  }

  @override
  Future<String?> fetchLinkPath(String token) async {
    if (!online) throw StateError('offline');
    return paths[token];
  }

  @override
  Future<bool> saveInstall(ManbaInstall install) {
    installs.add(install);
    final answer = accepts;
    return answer == null ? Completer<bool>().future : Future.value(answer);
  }
}

class FakeNative implements ManbaNative {
  FakeNative(this.evidence);

  InstallEvidence evidence;
  Map<String, Object?>? apple;

  @override
  Future<InstallEvidence> installEvidence() async => evidence;

  @override
  Future<Map<String, Object?>?> appleAdsAnswer(String token) async => apple;

  @override
  Future<String?> storageDirectory() async => null;
}

ManbaClick click(
  DateTime at, {
  String accountId = account,
  int recent = 1,
  String? deepPath = '/offer/12',
}) => ManbaClick(
  id: clickId,
  accountId: accountId,
  linkId: 'tt1x',
  network: 'TikTok',
  campaign: 'ramadan_1',
  clickedAt: at,
  deepPath: deepPath,
  recentClicks: recent,
);
