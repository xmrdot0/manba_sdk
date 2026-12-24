import 'attribution.dart';

/// Raise when a rule below changes. Stored with every decision.
/// `firebase/firestore.rules` checks the same rules: change both.
const attributionRulesVersion = 2;

/// The longest time between a click and the first open. Adjust's default.
const clickWindow = Duration(days: 7);

/// More clicks than this from one browser, for one network, in an hour.
const maxClicksPerHour = 20;

/// The campaign in the sample answer that Apple gives apps which did not come
/// from the App Store, such as builds from Xcode.
const _appleTestCampaign = '1234567890';

/// The store gives the start of a download in whole seconds.
const _downloadSlack = Duration(seconds: 1);

/// One tap on a Manba link, as the server stored it.
class ManbaClick {
  const ManbaClick({
    required this.id,
    required this.accountId,
    required this.linkId,
    required this.network,
    required this.clickedAt,
    this.campaign,
    this.adgroup,
    this.creative,
    this.label,
    this.deepPath,
    this.recentClicks = 1,
  });

  final String id;
  final String accountId;
  final String linkId;
  final String network;

  /// The server's clock.
  final DateTime clickedAt;
  final String? campaign;
  final String? adgroup;
  final String? creative;
  final String? label;
  final String? deepPath;

  /// This browser's clicks for this network in the last hour, with this one.
  final int recentClicks;
}

/// Did [click] bring this install? The same input always gives the same
/// answer. [click] is the one Google Play named, so it is certain that it led
/// to this install; what is left is whether it deserves the credit.
ManbaAttribution decideByClick({
  required ManbaClick click,
  required String accountId,
  required DateTime installedAt,
  required DateTime? downloadBeganAt,
}) {
  final (ManbaInstallStatus status, String? reason) = switch (click) {
    _ when click.accountId != accountId => (
      ManbaInstallStatus.organic,
      ManbaReason.otherApp,
    ),
    _
        when downloadBeganAt != null &&
            !click.clickedAt.isBefore(downloadBeganAt.add(_downloadSlack)) =>
      (ManbaInstallStatus.rejected, ManbaReason.clickAfterDownload),
    _ when click.recentClicks > maxClicksPerHour => (
      ManbaInstallStatus.rejected,
      ManbaReason.tooManyClicks,
    ),
    _ when installedAt.isAfter(click.clickedAt.add(clickWindow)) => (
      ManbaInstallStatus.organic,
      ManbaReason.outsideWindow,
    ),
    _ => (ManbaInstallStatus.attributed, null),
  };
  if (reason == ManbaReason.otherApp) {
    return ManbaAttribution(status: status, reason: reason);
  }
  return ManbaAttribution(
    status: status,
    reason: reason,
    matchType: 'play_referrer',
    network: click.network,
    campaign: click.campaign,
    adgroup: click.adgroup,
    creative: click.creative,
    label: click.label,
    linkId: click.linkId,
    clickId: click.id,
    clickedAt: click.clickedAt,
  );
}

/// The click ID the link page put in the store link, or null.
String? clickIdFromReferrer(String? referrer) {
  if (referrer == null) return null;
  try {
    final id = Uri.splitQueryString(referrer)['manba_click'];
    return id != null && RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ? id : null;
  } catch (_) {
    return null; // Not a query string.
  }
}

/// Apple's answer about its own ads.
ManbaAttribution decideByAppleAds(Map<String, Object?> answer) {
  if (answer['attribution'] != true) {
    return const ManbaAttribution(
      status: ManbaInstallStatus.organic,
      reason: ManbaReason.notAppleAds,
    );
  }
  String? id(String key) => answer[key]?.toString();
  if (id('campaignId') == _appleTestCampaign) {
    return const ManbaAttribution(
      status: ManbaInstallStatus.organic,
      reason: ManbaReason.appleTestData,
    );
  }
  return ManbaAttribution(
    status: ManbaInstallStatus.attributed,
    matchType: 'apple_ads',
    network: 'Apple Ads',
    // Apple gives numbers. The names are only in its campaign API.
    campaign: id('campaignId'),
    adgroup: id('adGroupId'),
    creative: id('adId'),
  );
}

/// The token of a Manba link, `https://<host>/l/<token>`, or null.
String? linkTokenFrom(Uri uri) {
  final parts = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (!uri.isScheme('https') || parts.length != 2 || parts.first != 'l') {
    return null;
  }
  return RegExp(r'^[a-z0-9_-]{4,40}$').hasMatch(parts.last) ? parts.last : null;
}
