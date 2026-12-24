import 'package:flutter_test/flutter_test.dart';
import 'package:manba_sdk/manba_sdk.dart';
import 'package:manba_sdk/src/attribution/decision.dart';

import 'fakes.dart';

void main() {
  final clicked = DateTime.utc(2026, 12, 24, 9, 10);

  ManbaAttribution decide({
    Duration opened = const Duration(minutes: 2),
    Duration? download = const Duration(seconds: 30),
    int recent = 1,
    String accountId = account,
  }) => decideByClick(
    click: click(clicked, recent: recent, accountId: accountId),
    accountId: account,
    installedAt: clicked.add(opened),
    downloadBeganAt: download == null ? null : clicked.add(download),
  );

  test('the click Google Play named wins, with all its levels', () {
    final a = decide();
    expect(a.status, ManbaInstallStatus.attributed);
    expect((a.network, a.campaign), ('TikTok', 'ramadan_1'));
    expect((a.matchType, a.linkId), ('play_referrer', 'tt1x'));
    expect(a.reason, isNull);
  });

  test('7 days, to the moment', () {
    expect(decide(opened: clickWindow).isAttributed, isTrue);
    final late = decide(opened: clickWindow + const Duration(seconds: 1));
    expect(late.status, ManbaInstallStatus.organic);
    expect(late.reason, ManbaReason.outsideWindow);
    expect(late.network, 'TikTok', reason: 'shows who nearly had it');
  });

  test('a click after the download began is fraud', () {
    final a = decide(download: const Duration(seconds: -9));
    expect(a.status, ManbaInstallStatus.rejected);
    expect(a.reason, ManbaReason.clickAfterDownload);
    // The store gives whole seconds, so the same second is not proof.
    expect(
      decide(download: const Duration(milliseconds: -900)).isAttributed,
      isTrue,
    );
    expect(decide(download: null).isAttributed, isTrue);
  });

  test('more than 20 clicks in an hour is fraud', () {
    expect(decide(recent: 20).isAttributed, isTrue);
    expect(decide(recent: 21).reason, ManbaReason.tooManyClicks);
  });

  test("another app's click says nothing about its source", () {
    final a = decide(accountId: 'other');
    expect(a.status, ManbaInstallStatus.organic);
    expect(a.reason, ManbaReason.otherApp);
    expect(a.network, isNull);
  });

  test('a phone whose clock is behind still counts', () {
    expect(decide(opened: const Duration(hours: -5)).isAttributed, isTrue);
  });

  test('the click ID in a store referrer', () {
    expect(clickIdFromReferrer(clickReferrer), clickId);
    for (final other in [
      null,
      '',
      'utm_source=google-play&utm_medium=organic',
      'manba_click=short',
      'manba_click=${clickId.toUpperCase()}',
      '%%%',
    ]) {
      expect(clickIdFromReferrer(other), isNull, reason: '$other');
    }
  });

  test('Apple Ads', () {
    final yes = decideByAppleAds({
      'attribution': true,
      'campaignId': 542370539,
      'adGroupId': 99,
    });
    expect(yes.isAttributed, isTrue);
    expect((yes.network, yes.campaign), ('Apple Ads', '542370539'));
    expect(decideByAppleAds({'attribution': false}).isAttributed, isFalse);
    expect(decideByAppleAds({}).reason, ManbaReason.notAppleAds);
  });

  test("Apple's sample answer, given to test builds, is not an ad", () {
    final sample = decideByAppleAds({
      'attribution': true,
      'orgId': 1234567890,
      'campaignId': 1234567890,
      'adGroupId': 1234567890,
      'adId': 1234567890,
    });
    expect(sample.status, ManbaInstallStatus.organic);
    expect(sample.reason, ManbaReason.appleTestData);
    expect((sample.network, sample.campaign), (null, null));
  });

  test('which addresses are Manba links', () {
    String? token(String uri) => linkTokenFrom(Uri.parse(uri));
    expect(token('https://go.example.com/l/tt1x?c=eid'), 'tt1x');
    for (final other in [
      'http://go.example.com/l/tt1x',
      'https://go.example.com/tt1x',
      'https://go.example.com/l/a/b',
      'https://go.example.com/l/%2e%2e',
      'myapp://l/tt1x',
    ]) {
      expect(token(other), isNull, reason: other);
    }
  });

  test('an attribution survives being saved', () {
    final a = decide();
    final b = ManbaAttribution.fromJson(a.toJson());
    expect(b.toJson(), a.toJson());
    expect(b.clickedAt, a.clickedAt);
  });
}
