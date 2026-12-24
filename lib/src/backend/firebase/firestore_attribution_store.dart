import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../attribution/decision.dart';
import '../../core/log.dart';
import '../../core/version.dart';
import '../manba_backend.dart';
import 'firestore_backend.dart';

const _maxReferrerLength = 500;

/// Reads one click or link by its ID, and writes this phone's install. The
/// security rules allow nothing more, and check every decision again.
class FirestoreAttributionStore implements ManbaAttributionStore {
  FirestoreAttributionStore(this._firestore, {required this.accountId});

  final FirebaseFirestore _firestore;
  final String accountId;

  Future<Map<String, dynamic>?> _get(String path) async =>
      (await _firestore
              .doc(path)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 10)))
          .data();

  @override
  Future<ManbaClick?> fetchClick(String id) async =>
      clickFrom(id, await _get('clicks/$id'));

  @override
  Future<String?> fetchLinkPath(String token) async {
    final link = await _get('links/$token');
    if (link == null || link['accountId'] != accountId) return null;
    final path = link['deepPath'];
    return path is String && path.isNotEmpty ? path : null;
  }

  @override
  Future<bool> saveInstall(ManbaInstall install) async {
    try {
      await _firestore
          .doc('installs/${install.id}')
          .set(
            installFields(install, accountId: accountId),
            SetOptions(merge: true),
          );
      return true;
    } catch (error) {
      manbaLog('Install rejected: $error');
      return false;
    }
  }

  @visibleForTesting
  static ManbaClick? clickFrom(String id, Map<String, dynamic>? data) {
    if (data == null) return null;
    String? text(String key) => switch (data[key]) {
      final String s when s.isNotEmpty => s,
      _ => null,
    };
    final account = text('accountId');
    final link = text('linkId');
    final network = text('network');
    final ts = data['ts'];
    if (account == null ||
        link == null ||
        network == null ||
        ts is! Timestamp) {
      return null;
    }
    final recent = data['recent'];
    return ManbaClick(
      id: id,
      accountId: account,
      linkId: link,
      network: network,
      clickedAt: ts.toDate().toUtc(),
      campaign: text('campaign'),
      adgroup: text('adgroup'),
      creative: text('creative'),
      label: text('label'),
      deepPath: text('deepPath'),
      recentClicks: recent is int ? recent : 1,
    );
  }

  /// Pure, so it can be tested on its own.
  @visibleForTesting
  static Map<String, Object?> installFields(
    ManbaInstall install, {
    required String accountId,
  }) {
    final a = install.attribution;
    final app = FirestoreBackend.appFields(install.device);
    final referrer = install.referrer;
    return {
      'accountId': accountId,
      'anonId': install.anonId,
      'installedAt': Timestamp.fromDate(install.installedAt),
      'updatedAt': FieldValue.serverTimestamp(),
      'device': FirestoreBackend.deviceFields(install.id, install.device),
      if (app.isNotEmpty) 'app': app,
      'sdk': {'name': 'flutter', 'v': manbaSdkVersion},
      'rulesVersion': install.rulesVersion,
      'status': a.status.name,
      'reason': ?a.reason,
      'matchType': ?a.matchType,
      'network': ?a.network,
      'campaign': ?a.campaign,
      'adgroup': ?a.adgroup,
      'creative': ?a.creative,
      'label': ?a.label,
      'linkId': ?a.linkId,
      'clickId': ?a.clickId,
      if (a.clickedAt case final at?) 'clickedAt': Timestamp.fromDate(at),
      if (install.downloadBeganAt case final at?)
        'downloadBeganAt': Timestamp.fromDate(at),
      if (referrer != null && referrer.isNotEmpty)
        'referrer': referrer.length <= _maxReferrerLength
            ? referrer
            : referrer.substring(0, _maxReferrerLength),
    };
  }
}
