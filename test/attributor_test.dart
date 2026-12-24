import 'package:flutter_test/flutter_test.dart';
import 'package:manba_sdk/manba_sdk.dart';
import 'package:manba_sdk/src/attribution/attributor.dart';
import 'package:manba_sdk/src/attribution/native.dart';
import 'package:manba_sdk/src/core/manba_client.dart';

import 'fakes.dart';

/// One phone, which can be restarted with what it remembers.
class Phone {
  Phone(this.native);

  final FakeNative native;
  final storage = MemoryStorage();
  final backend = FakeBackend();
  final store = FakeStore();
  final attributions = <ManbaAttribution>[];
  final links = <ManbaDeepLink>[];
  DateTime now = DateTime.utc(2026, 12, 24, 9, 12);
  late ManbaClient client;

  Attributor launch() {
    client = ManbaClient(
      backend: backend,
      storage: storage,
      accountId: account,
      device: phone,
      clock: () => now,
    )..start();
    final attributor = Attributor(
      client: client,
      storage: storage,
      store: store,
      native: native,
      onAttribution: attributions.add,
      onDeepLink: links.add,
      clock: () => now,
    );
    addTearDown(attributor.dispose);
    return attributor;
  }
}

void main() {
  Phone fromLink({bool stored = true}) {
    final p = Phone(FakeNative(const InstallEvidence(referrer: clickReferrer)));
    if (stored) {
      p.store.clicks[clickId] = click(
        p.now.subtract(const Duration(minutes: 2)),
      );
    }
    return p;
  }

  test('an install from a link: decided, recorded, and opened', () async {
    final p = fromLink();
    await p.launch().run();

    expect(p.attributions.single.network, 'TikTok');
    expect(p.links.single.path, '/offer/12');
    expect(p.links.single.isDeferred, isTrue);
    expect(p.backend.names, [
      'App Launched',
      'App Installed',
      'Install Attributed',
      'Deep Link Opened',
    ]);
    expect(p.store.statuses, [
      ManbaInstallStatus.pending,
      ManbaInstallStatus.attributed,
    ]);
    expect(p.store.installs.last.id, p.client.deviceId);
  });

  test('later events carry the source, also after a restart', () async {
    final p = fromLink();
    await p.launch().run();
    p.client.recordEvent('Added');
    expect(p.backend.records.last.attribution?.network, 'TikTok');

    await p.launch().run();
    p.client.recordEvent('Added');
    expect(p.backend.records.last.attribution?.campaign, 'ramadan_1');
  });

  test('it all happens once', () async {
    final p = fromLink();
    final attributor = p.launch();
    await attributor.run();
    await attributor.run();
    await p.launch().run();

    expect(p.attributions, hasLength(1));
    expect(p.links, hasLength(1));
    expect(p.store.installs, hasLength(2));
    expect(p.backend.names.where((n) => n == 'App Installed'), hasLength(1));
  });

  test(
    'a refused decision is sent again at every launch, until it is stored',
    () async {
      final p = fromLink()..store.accepts = false;
      final attributor = p.launch();
      await attributor.run();
      await pumpEventQueue();
      await attributor.run(); // Coming back to the app does not send it again.
      expect(p.store.installs, hasLength(2));

      final anonId = p.store.installs.last.anonId;
      p.client.logout();
      await p.launch().run();
      await pumpEventQueue();
      expect(p.store.installs, hasLength(3));

      p.store.accepts = true;
      await p.launch().run();
      await pumpEventQueue();
      await p.launch().run();
      expect(p.store.installs, hasLength(4));
      final last = p.store.installs.last;
      expect(last.attribution.network, 'TikTok');
      expect(last.referrer, clickReferrer);
      expect(last.anonId, anonId, reason: 'the one from the first open');

      // Only the server hears it again: not the app, and not the events.
      expect(p.attributions, hasLength(1));
      expect(p.links, hasLength(1));
      expect(
        p.backend.names.where((n) => n == 'Install Attributed'),
        hasLength(1),
      );
    },
  );

  test('closed before the server answered: sent again', () async {
    final p = fromLink()..store.accepts = null;
    await p.launch().run();
    p.store.accepts = true;
    await p.launch().run();
    expect(p.store.statuses.last, ManbaInstallStatus.attributed);
    expect(p.store.installs, hasLength(3));
  });

  test('opted out before it was stored: not sent again', () async {
    final p = fromLink()..store.accepts = false;
    await p.launch().run();
    final next = p.launch();
    p.client.setOptOut(true);
    await next.run();
    expect(p.store.installs, hasLength(2));
  });

  test('an organic install', () async {
    final p = Phone(
      FakeNative(
        const InstallEvidence(
          referrer: 'utm_source=google-play&utm_medium=organic',
        ),
      ),
    );
    await p.launch().run();
    expect(p.attributions.single.status, ManbaInstallStatus.organic);
    expect(p.attributions.single.reason, ManbaReason.noClick);
    expect(p.backend.names, isNot(contains('Install Attributed')));
    expect(p.links, isEmpty);
  });

  test(
    'offline on the first open: decided later, with the first time',
    () async {
      final p = fromLink()..store.online = false;
      final opened = p.now;
      await p.launch().run();
      expect(p.attributions, isEmpty);
      expect(p.store.statuses, [ManbaInstallStatus.pending]);

      p.now = p.now.add(const Duration(hours: 5));
      p.store.online = true;
      await p.launch().run();
      expect(p.attributions.single.isAttributed, isTrue);
      expect(p.store.installs.last.installedAt, opened);
    },
  );

  test('a deferred link that comes late does not move the user', () async {
    final p = fromLink()..store.online = false;
    final attributor = p.launch();
    await attributor.run();
    p.now = p.now.add(deferredLinkPatience + const Duration(seconds: 1));
    p.store.online = true;
    await attributor.run();
    expect(p.attributions.single.isAttributed, isTrue);
    expect(p.links, isEmpty);
  });

  test('a click that never arrives ends as organic after a day', () async {
    final p = fromLink(stored: false);
    await p.launch().run();
    expect(p.attributions, isEmpty);
    p.now = p.now.add(const Duration(hours: 25));
    await p.launch().run();
    expect(p.attributions.single.reason, ManbaReason.clickNotFound);
  });

  test('a store that never answers ends as organic after a day', () async {
    final p = Phone(FakeNative(const InstallEvidence(unavailable: true)));
    await p.launch().run();
    expect(p.attributions, isEmpty);
    p.now = p.now.add(const Duration(hours: 25));
    await p.launch().run();
    expect(p.attributions.single.reason, ManbaReason.noEvidence);
  });

  test('fraud gets no credit and opens nothing', () async {
    final p = fromLink();
    p.store.clicks[clickId] = click(p.now, recent: 500);
    await p.launch().run();
    expect(p.attributions.single.status, ManbaInstallStatus.rejected);
    expect(p.links, isEmpty);
    expect(p.backend.names, isNot(contains('Install Attributed')));
  });

  test('users from before Manba are not new installs', () async {
    final p = Phone(FakeNative(const InstallEvidence(alreadyInstalled: true)));
    await p.launch().run();
    expect(p.attributions.single.status, ManbaInstallStatus.existing);
    expect(p.backend.names, ['App Launched']);
  });

  test('an update while pending does not make a new install old', () async {
    final p = fromLink()..store.online = false;
    await p.launch().run();
    p.native.evidence = const InstallEvidence(
      referrer: clickReferrer,
      alreadyInstalled: true,
    );
    p.store.online = true;
    await p.launch().run();
    expect(p.attributions.single.isAttributed, isTrue);
  });

  test('Apple Ads: waits for the answer', () async {
    final p = Phone(FakeNative(const InstallEvidence(appleToken: 't')));
    final attributor = p.launch();
    await attributor.run();
    expect(attributor.current?.status, ManbaInstallStatus.pending);
    p.native.apple = {'attribution': true, 'campaignId': 7};
    await attributor.run();
    expect(p.attributions.single.network, 'Apple Ads');
  });

  test('opted out: nothing is asked, stored or sent', () async {
    final p = fromLink();
    final attributor = p.launch();
    p.client.setOptOut(true);
    await attributor.run();
    expect(p.store.installs, isEmpty);
    expect(attributor.current, isNull);
  });
}
