import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manba_sdk/manba_sdk.dart';
import 'package:manba_sdk/src/backend/firebase/firestore_attribution_store.dart';
import 'package:manba_sdk/src/backend/firebase/firestore_backend.dart';
import 'package:manba_sdk/src/backend/manba_backend.dart';
import 'package:manba_sdk/src/core/record.dart';

import 'fakes.dart';

void main() {
  final at = DateTime.utc(2026, 12, 24, 9, 12);

  test('an install, as firestore.rules expects it', () {
    final fields = FirestoreAttributionStore.installFields(
      ManbaInstall(
        id: 'd-1',
        anonId: 'a-1',
        installedAt: at,
        device: phone,
        rulesVersion: 1,
        referrer: 'x' * 900,
        attribution: ManbaAttribution(
          status: ManbaInstallStatus.attributed,
          matchType: 'play_referrer',
          network: 'TikTok',
          linkId: 'tt1x',
          clickId: clickId,
          clickedAt: at,
        ),
      ),
      accountId: account,
    );
    expect(fields.keys, isNot(contains('reason')));
    expect(fields.keys, isNot(contains('campaign')));
    expect(fields['status'], 'attributed');
    expect(fields['clickedAt'], Timestamp.fromDate(at));
    expect((fields['referrer']! as String).length, 500);
    expect((fields['device']! as Map)['id'], 'd-1');
  });

  test('a click, and one that is not usable', () {
    final data = {
      'accountId': account,
      'linkId': 'tt1x',
      'network': 'TikTok',
      'recent': 3,
      'ts': Timestamp.fromDate(at),
    };
    final click = FirestoreAttributionStore.clickFrom(clickId, data)!;
    expect(click.clickedAt, at);
    expect(click.recentClicks, 3);
    expect(FirestoreAttributionStore.clickFrom(clickId, null), isNull);
    expect(
      FirestoreAttributionStore.clickFrom(clickId, {...data, 'ts': 'soon'}),
      isNull,
    );
  });

  test('an event carries the source of its install', () {
    final writes = FirestoreBackend.writesFor(
      ManbaRecord(
        id: 'e',
        type: ManbaRecordType.event,
        name: 'Charged',
        ts: at,
        anonId: 'a-1',
        deviceId: 'd-1',
        device: phone,
        attribution: const ManbaAttribution(
          status: ManbaInstallStatus.attributed,
          network: 'TikTok',
        ),
      ),
      accountId: account,
    );
    expect(writes.map((w) => w.path), ['events/e', 'profiles/a-1']);
    expect(writes.first.data['attr'], {
      'status': 'attributed',
      'network': 'TikTok',
    });
  });
}
