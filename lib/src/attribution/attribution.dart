/// What was decided about an install.
enum ManbaInstallStatus {
  /// The evidence has not arrived yet, such as when the phone is offline.
  pending,

  /// A link or an ad brought it.
  attributed,

  /// Nothing we can prove brought it.
  organic,

  /// A click claimed it, and the click looks like fraud.
  rejected,

  /// The app was already installed when Manba was added to it.
  existing,
}

/// Where this install came from.
class ManbaAttribution {
  const ManbaAttribution({
    required this.status,
    this.reason,
    this.matchType,
    this.network,
    this.campaign,
    this.adgroup,
    this.creative,
    this.label,
    this.linkId,
    this.clickId,
    this.clickedAt,
  });

  factory ManbaAttribution.fromJson(Map<String, Object?> json) {
    String? text(String key) => switch (json[key]) {
      final String s => s,
      _ => null,
    };
    final clickedAt = json['clickedAt'];
    return ManbaAttribution(
      status: ManbaInstallStatus.values.byName(json['status']! as String),
      reason: text('reason'),
      matchType: text('matchType'),
      network: text('network'),
      campaign: text('campaign'),
      adgroup: text('adgroup'),
      creative: text('creative'),
      label: text('label'),
      linkId: text('linkId'),
      clickId: text('clickId'),
      clickedAt: clickedAt is int
          ? DateTime.fromMicrosecondsSinceEpoch(clickedAt, isUtc: true)
          : null,
    );
  }

  final ManbaInstallStatus status;

  /// Why it is not attributed. One of [ManbaReason].
  final String? reason;

  /// The proof: `play_referrer` or `apple_ads`.
  final String? matchType;

  /// Such as `TikTok` or `WhatsApp`, as named on the link.
  final String? network;
  final String? campaign;
  final String? adgroup;
  final String? creative;

  /// The link's free value, such as an influencer's code.
  final String? label;
  final String? linkId;
  final String? clickId;
  final DateTime? clickedAt;

  bool get isAttributed => status == ManbaInstallStatus.attributed;
  bool get isFinal => status != ManbaInstallStatus.pending;

  Map<String, Object?> toJson() => {
    'status': status.name,
    'reason': reason,
    'matchType': matchType,
    'network': network,
    'campaign': campaign,
    'adgroup': adgroup,
    'creative': creative,
    'label': label,
    'linkId': linkId,
    'clickId': clickId,
    'clickedAt': clickedAt?.microsecondsSinceEpoch,
  };
}

/// Why an install has no source. The dashboard explains each in words.
abstract final class ManbaReason {
  /// The store named no click of ours: the usual organic install.
  static const noClick = 'no_click';

  /// The store named a click that was never stored.
  static const clickNotFound = 'click_not_found';

  /// The click is another app's.
  static const otherApp = 'other_app';

  /// More than 7 days between the click and the first open.
  static const outsideWindow = 'outside_window';

  /// The click came after the download began: click injection.
  static const clickAfterDownload = 'click_after_download';

  /// Too many clicks from one browser in an hour.
  static const tooManyClicks = 'too_many_clicks';

  /// Apple says no Apple ad brought it. iOS has no other proof yet.
  static const notAppleAds = 'not_apple_ads';

  /// Apple sent its sample answer: a test build, not from the App Store.
  static const appleTestData = 'apple_test_data';

  /// The store, or Apple, never answered.
  static const noEvidence = 'no_evidence';
  static const alreadyInstalled = 'already_installed';
}

/// A place in the app that a link points to.
class ManbaDeepLink {
  const ManbaDeepLink({
    required this.path,
    required this.isDeferred,
    this.linkId,
  });

  /// Such as `/offer/12`, with its query. Comes from a link: check it against
  /// your own routes, and never pay or change an account because of it alone.
  final String path;

  /// True when the link was tapped before the app was installed.
  final bool isDeferred;
  final String? linkId;
}
