import 'package:flutter_test/flutter_test.dart';
import 'package:manba_sdk/manba_sdk.dart';
import 'package:manba_sdk/src/attribution/native.dart';
import 'package:manba_sdk/src/backend/manba_backend.dart';

import 'fakes.dart';

/// The public API, on a backend that is not Firebase.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;
  late FakeStore store;

  setUp(() {
    backend = FakeBackend();
    store = FakeStore();
    Manba.connectorForTesting =
        ({required accountId, required token, required region}) async =>
            ManbaConnection(backend: backend, attribution: store);
    Manba.storageForTesting = MemoryStorage();
    Manba.deviceForTesting = phone;
    Manba.nativeForTesting = FakeNative(
      const InstallEvidence(referrer: clickReferrer),
    );
    store.clicks[clickId] = click(DateTime.now().toUtc());
    store.paths['tt1x'] = '/offer/12';
  });

  tearDown(() async {
    await Manba.resetForTesting();
    Manba.connectorForTesting = null;
    Manba.storageForTesting = null;
    Manba.deviceForTesting = null;
    Manba.nativeForTesting = null;
  });

  Future<void> init() async {
    await Manba.init(accountId: account, token: 't');
    await pumpEventQueue();
  }

  test('an app that listens late still gets its source and link', () async {
    await init();
    expect((await Manba.getAttribution())?.network, 'TikTok');
    expect((await Manba.onAttributionChanged.first).campaign, 'ramadan_1');
    final links = <ManbaDeepLink>[];
    final listening = Manba.onDeepLink.listen(links.add);
    await pumpEventQueue();
    expect(links.single.path, '/offer/12');
    await listening.cancel();

    // And never a second time.
    final again = Manba.onDeepLink.listen(links.add);
    await pumpEventQueue();
    expect(links, hasLength(1));
    await again.cancel();
  });

  test('a link that opened the app', () async {
    store.clicks.clear();
    final links = <ManbaDeepLink>[];
    Manba.onDeepLink.listen(links.add);
    await init();
    final manba = Uri.parse('https://go.example.com/l/tt1x');
    expect(await Manba.handleLink(manba), isTrue);
    await pumpEventQueue();
    expect(links.single.isDeferred, isFalse);
    expect(links.single.linkId, 'tt1x');

    for (final other in [
      'https://shop.com/offer/12',
      'https://go.example.com/l/unknown',
    ]) {
      expect(await Manba.handleLink(Uri.parse(other)), isFalse);
    }
    store.online = false;
    expect(await Manba.handleLink(manba), isFalse);
  });

  test('a purchase with an order number always has the same ID', () async {
    await init();
    for (final order in ['ord_1', 'ord_1', 'ord_2']) {
      await Manba.recordChargedEvent({
        'Amount': 86.5,
        'Currency': 'SAR',
        'Charged ID': order,
      });
    }
    final [a, b, c] = backend.records
        .where((r) => r.name == 'Charged')
        .map((r) => r.id)
        .toList();
    expect(a, matches(r'^[0-9a-f]{32}$'));
    expect(a, b);
    expect(a, isNot(c));
  });

  test('who the user is, as in Nabd', () async {
    await init();
    await Manba.onUserLogin({'Identity': 42, 'Name': 'A'});
    await Manba.logEvent('Added');
    final before = backend.records.last;
    await Manba.logout();
    await Manba.logEvent('Added');
    expect(before.identity, '42');
    expect(backend.records.last.identity, isNull);
    expect(backend.records.last.anonId, isNot(before.anonId));
    expect(backend.records.last.deviceId, before.deviceId);
  });

  test('nothing throws without init, or with a bad account', () async {
    await Manba.recordEvent('Added');
    expect(await Manba.getAttribution(), isNull);
    await Manba.init(accountId: 'not valid!', token: 't');
    await Manba.recordEvent('Added');
    expect(await Manba.handleLink(Uri.parse('https://x.com/l/tt1x')), isFalse);
    expect(backend.records, isEmpty);
  });

  test('a backend that fails leaves the app alone', () async {
    Manba.connectorForTesting =
        ({required accountId, required token, required region}) =>
            throw StateError('no');
    await init();
    await Manba.recordEvent('Added');
    expect(await Manba.getAttribution(), isNull);
  });
}
