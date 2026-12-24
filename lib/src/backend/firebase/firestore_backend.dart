import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../attribution/attribution.dart';
import '../../core/device_info.dart';
import '../../core/log.dart';
import '../../core/record.dart';
import '../../core/version.dart';
import '../manba_backend.dart';

/// One document to write. Writes always merge into what is there.
typedef ManbaWrite = ({String path, Map<String, Object?> data});

const _eventLifetime = Duration(days: 90);

/// Writes events and profiles straight to Firestore, in the same documents as
/// Nabd. The SDK never reads them: the security rules deny it.
///
/// Firestore keeps unsent writes on disk and sends them when back online.
class FirestoreBackend implements ManbaBackend {
  FirestoreBackend(this._firestore, {required this.accountId});

  final FirebaseFirestore _firestore;
  final String accountId;

  @override
  void send(ManbaRecord record) {
    final batch = _firestore.batch();
    for (final write in writesFor(record, accountId: accountId)) {
      batch.set(
        _firestore.doc(write.path),
        write.data,
        SetOptions(merge: true),
      );
    }
    // Not awaited: the future completes only once the server has the write,
    // which can be days later on an offline device.
    batch.commit().catchError((Object error) {
      manbaLog('Write rejected: $error');
    });
  }

  @override
  void setOffline(bool offline) {
    final result = offline
        ? _firestore.disableNetwork()
        : _firestore.enableNetwork();
    result.catchError((Object error) {
      manbaLog('Could not change offline mode: $error');
    });
  }

  static Map<String, Object> deviceFields(String deviceId, ManbaDeviceInfo d) =>
      {
        'id': deviceId,
        'os': d.os,
        'osv': ?d.osVersion,
        'model': ?d.model,
        'brand': ?d.brand,
        'physical': ?d.isPhysical,
        'lang': ?d.language,
        'tz': ?d.timezoneName,
        'tzOffset': ?d.timezoneOffsetMinutes,
      };

  /// Copied onto every event, so revenue can be added up by source without
  /// looking up the install.
  static Map<String, Object>? _attributionFields(ManbaAttribution? a) {
    if (a == null) return null;
    return {
      'status': a.status.name,
      'network': ?a.network,
      'campaign': ?a.campaign,
      'adgroup': ?a.adgroup,
      'creative': ?a.creative,
      'linkId': ?a.linkId,
    };
  }

  static Map<String, Object> appFields(ManbaDeviceInfo device) => {
    'v': ?device.appVersion,
    'build': ?device.appBuild,
    'id': ?device.appId,
  };

  /// Turns a record into documents. Pure, so it can be tested on its own.
  @visibleForTesting
  static List<ManbaWrite> writesFor(
    ManbaRecord record, {
    required String accountId,
  }) {
    final identity = record.identity;
    // Holds the account, so that two apps can each have a user "42". The ID is
    // encoded because it may contain "/", which also keeps ":" out of it.
    final userKey = identity == null
        ? null
        : 'u_$accountId:${Uri.encodeComponent(identity)}';
    final profileId = userKey ?? record.anonId;
    final isLogin = record.type == ManbaRecordType.login;
    final isProfileChange = record.type == ManbaRecordType.profile;
    final device = deviceFields(record.deviceId, record.device);
    final app = appFields(record.device);

    return [
      if (!isProfileChange)
        (
          path: 'events/${record.id}',
          data: {
            'accountId': accountId,
            'type': record.type.name,
            'name': ?record.name,
            'ts': Timestamp.fromDate(record.ts),
            'receivedAt': FieldValue.serverTimestamp(),
            'expireAt': Timestamp.fromDate(record.ts.add(_eventLifetime)),
            'anonId': record.anonId,
            'identity': ?identity,
            'profileId': profileId,
            'props': record.props,
            'device': device,
            if (app.isNotEmpty) 'app': app,
            'items': ?record.items,
            'session': ?record.session,
            'attr': ?_attributionFields(record.attribution),
            'sdk': {'name': 'flutter', 'v': manbaSdkVersion},
          },
        ),
      (
        path: 'profiles/$profileId',
        data: {
          'accountId': accountId,
          'identity': ?identity,
          if (isLogin) 'anonIds': FieldValue.arrayUnion([record.anonId]),
          // Left out when empty: merging an empty map would erase the field.
          if ((isLogin || isProfileChange) && record.props.isNotEmpty)
            'properties': record.props,
          // One entry per phone, so a user on two phones keeps two.
          'devices': {
            record.deviceId: {
              ...device,
              'app': app,
              'lastSeen': FieldValue.serverTimestamp(),
            },
          },
          'lastSeen': FieldValue.serverTimestamp(),
        },
      ),
      if (isLogin) ...[
        (
          path: 'identities/$userKey',
          data: {
            'accountId': accountId,
            'identity': identity,
            'anonIds': FieldValue.arrayUnion([record.anonId]),
            'updatedAt': FieldValue.serverTimestamp(),
          },
        ),
        // Events recorded before login keep their anonId. This
        // link is how they are attributed to the user when querying.
        (
          path: 'anon/${record.anonId}',
          data: {
            'accountId': accountId,
            'identity': identity,
            'profileId': profileId,
            'linkedAt': FieldValue.serverTimestamp(),
          },
        ),
      ],
    ];
  }
}
