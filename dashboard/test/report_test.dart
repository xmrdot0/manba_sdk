import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:manba_dashboard/data/link_rules.dart';
import 'package:manba_dashboard/data/models.dart';
import 'package:manba_dashboard/data/report.dart';

InstallItem install(
  String id,
  String status, {
  String? network,
  String? campaign,
  DateTime? at,
}) => InstallItem(
  id: id,
  source: Source(status: status, network: network, campaign: campaign),
  installedAt: at,
);

EventItem purchase(
  String installId,
  Object? amount, {
  Object? currency = 'SAR',
  Source source = const Source(),
}) => EventItem(
  id: 'e',
  type: 'event',
  name: 'Charged',
  profileId: 'a',
  anonId: 'a',
  props: {'Amount': amount, 'Currency': currency},
  device: DeviceDetails(id: installId),
  source: source,
);

void main() {
  const tiktok = Source(network: 'TikTok', campaign: 'ramadan');
  final now = DateTime(2026, 12, 24, 15);

  test('each source gets its clicks, installs and sales', () {
    final report = Report.from(
      ReportData(
        clicks: const [
          ClickItem(source: tiktok),
          ClickItem(source: tiktok),
          ClickItem(source: Source(network: 'Snap')),
        ],
        installs: [
          install('1', 'attributed', network: 'TikTok', at: now),
          install('2', 'organic', at: now.subtract(const Duration(days: 1))),
          install('3', 'rejected', network: 'TikTok', at: now),
          install('4', 'existing', at: now),
        ],
        purchases: [
          purchase('1', 100),
          purchase('1', 50.5, currency: 'sar'),
          purchase('1', 5, currency: 'USD'),
          purchase('2', 20),
          purchase('3', 900),
        ],
      ),
      now: now,
    );
    final rows = {for (final r in report.rows) r.name: r};
    expect(report.rows.first.name, 'TikTok');
    final row = rows['TikTok']!;
    expect((row.clicks, row.installs, row.rejected), (2, 1, 1));
    expect(row.conversion, 0.5);
    expect(row.revenue, {'SAR': 150.5, 'USD': 5});
    expect(rows['Organic']!.revenue, {'SAR': 20});
    expect(rows['Rejected']!.revenue, {'SAR': 900});
    expect(rows['Snap']!.conversion, 0);

    expect(report.installs, 3, reason: 'not the one from before Manba');
    expect(report.installsByDay.length, 7);
    expect(report.installsByDay[DateTime(2026, 12, 24)], 2);
    expect(report.installsByDay[DateTime(2026, 12, 23)], 1);
  });

  test('a purchase made before the decision goes where its install went', () {
    final rows = Report.from(
      ReportData(
        installs: [install('1', 'attributed', network: 'TikTok')],
        purchases: [
          purchase('1', 10, source: const Source(status: 'pending')),
          // Its install is from before the period.
          purchase(
            '9',
            30,
            source: const Source(status: 'attributed', network: 'Snap'),
          ),
        ],
      ),
      now: now,
    ).rows;
    expect(
      {for (final r in rows) r.name: r.revenue['SAR']},
      {'TikTok': 10, 'Snap': 30},
    );
  });

  test('by campaign, and by link', () {
    const data = ReportData(
      clicks: [
        ClickItem(source: tiktok),
        ClickItem(
          source: Source(network: 'TikTok', linkId: 'tt1x'),
        ),
      ],
    );
    List<String> names(ReportLevel level) => [
      for (final r in Report.from(data, level: level, now: now).rows) r.name,
    ];
    expect(names(ReportLevel.campaign), [
      'TikTok / ramadan',
      'TikTok / no campaign',
    ]);
    expect(names(ReportLevel.link), ['TikTok / no link', 'TikTok / tt1x']);
  });

  test('fake data of the wrong shape breaks nothing', () {
    final report = Report.from(
      ReportData(
        clicks: [
          ClickItem.fromMap(const {'network': 7, 'ts': 'x'}),
        ],
        installs: [
          InstallItem.fromMap('1', const {'device': 3}),
        ],
        purchases: [
          purchase('1', 'free'),
          purchase('1', double.infinity),
          purchase('1', 3, currency: 9),
        ],
      ),
      now: now,
    );
    expect(report.revenue, {'?': 3});
  });

  test('money', () {
    expect(formatMoney(const {}), '—');
    expect(
      formatMoney(const {'SAR': 1234567.5, 'USD': -20}),
      '1,234,567.50 SAR + -20.00 USD',
    );
  });

  test('every decision is explained', () {
    String explain(String status, String? reason) => InstallItem.fromMap('1', {
      'status': status,
      'reason': reason,
      'network': 'TikTok',
      'matchType': 'play_referrer',
      'clickedAt': now.subtract(const Duration(minutes: 2)),
      'installedAt': now,
    }).explanation;
    expect(
      explain('attributed', null),
      'Google Play returned the ID of a TikTok click, 2 minutes before the '
      'first open.',
    );
    for (final reason in [
      'no_click',
      'click_not_found',
      'other_app',
      'outside_window',
      'click_after_download',
      'too_many_clicks',
      'not_apple_ads',
      'apple_test_data',
      'no_evidence',
    ]) {
      expect(explain('organic', reason), isNot(reason), reason: reason);
    }
  });

  test('what a link may lead to: the same as firestore.rules', () {
    expect(LinkRules.androidPackage('com.shop.app'), isNull);
    expect(LinkRules.androidPackage('shop'), isNotNull);
    expect(LinkRules.appStoreUrl('https://apps.apple.com/app/id1'), isNull);
    expect(LinkRules.appStoreUrl('https://evil.com/'), isNotNull);
    expect(LinkRules.webUrl('javascript:alert(1)'), isNotNull);
    for (final path in ['/', '/offer/12', '/a?b=c', '']) {
      expect(LinkRules.deepPath(path), isNull, reason: path);
    }
    for (final path in ['offer', '//evil.com', '/a b']) {
      expect(LinkRules.deepPath(path), isNotNull, reason: path);
    }
    expect(newLinkToken(Random(1)), matches(r'^[a-z0-9]{8}$'));
  });
}
