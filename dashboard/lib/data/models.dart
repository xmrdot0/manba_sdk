/// What the dashboard shows. Anyone holding the SDK's API key can write data,
/// so nothing here assumes a field exists or has the right type.
library;

/// Where an install came from.
class Source {
  const Source({
    this.status,
    this.network,
    this.campaign,
    this.adgroup,
    this.creative,
    this.label,
    this.linkId,
  });

  factory Source.fromMap(Map<String, dynamic> data) => Source(
    status: asText(data['status']),
    network: asText(data['network']),
    campaign: asText(data['campaign']),
    adgroup: asText(data['adgroup']),
    creative: asText(data['creative']),
    label: asText(data['label']),
    linkId: asText(data['linkId']),
  );

  /// pending, attributed, organic, rejected or existing. Null on events from
  /// before the install was known, and on clicks and links.
  final String? status;
  final String? network;
  final String? campaign;
  final String? adgroup;
  final String? creative;
  final String? label;
  final String? linkId;

  Map<String, Object?> get rows => {
    'network': ?network,
    'campaign': ?campaign,
    'ad group': ?adgroup,
    'creative': ?creative,
    'label': ?label,
    'link': ?linkId,
  };
}

/// One open of a link.
class ClickItem {
  const ClickItem({required this.source, this.accountId, this.ts});

  factory ClickItem.fromMap(Map<String, dynamic> data) => ClickItem(
    accountId: asText(data['accountId']),
    source: Source.fromMap(data),
    ts: asDate(data['ts']),
  );

  final String? accountId;
  final Source source;
  final DateTime? ts;
}

/// One app on one phone.
class InstallItem {
  const InstallItem({
    required this.id,
    required this.source,
    this.accountId,
    this.reason,
    this.matchType,
    this.installedAt,
    this.clickedAt,
    this.downloadBeganAt,
    this.referrer,
    this.device = const DeviceDetails(),
  });

  factory InstallItem.fromMap(String id, Map<String, dynamic> data) =>
      InstallItem(
        id: id,
        accountId: asText(data['accountId']),
        source: Source.fromMap(data),
        reason: asText(data['reason']),
        matchType: asText(data['matchType']),
        installedAt: asDate(data['installedAt']),
        clickedAt: asDate(data['clickedAt']),
        downloadBeganAt: asDate(data['downloadBeganAt']),
        referrer: asText(data['referrer']),
        device: DeviceDetails.fromMap(asMap(data['device']), data['app']),
      );

  final String id;
  final String? accountId;
  final Source source;
  final String? reason;
  final String? matchType;
  final DateTime? installedAt;
  final DateTime? clickedAt;
  final DateTime? downloadBeganAt;
  final String? referrer;
  final DeviceDetails device;

  String get status => source.status ?? 'pending';

  /// Phones that had the app before Manba was added are not new installs.
  bool get isNew => status != 'existing';

  /// Why it was decided this way, for someone who has to defend the number.
  String get explanation {
    final network = source.network ?? 'a network';
    return switch ((status, reason)) {
      ('attributed', _) when matchType == 'apple_ads' =>
        'Apple confirmed that an Apple ad brought this install.',
      ('attributed', _) =>
        'Google Play returned the ID of a $network click$_clickToOpen.',
      ('pending', _) =>
        'Not decided yet. The phone was offline, or the store has not '
            'answered. It tries again for a day.',
      ('existing', _) =>
        'The app was on this phone before Manba was added to it.',
      (_, 'no_click') => 'The store named no click of ours: organic.',
      (_, 'click_not_found') =>
        'The store named a click that was never recorded.',
      (_, 'other_app') => 'The click belongs to another app.',
      (_, 'outside_window') =>
        'The $network click was more than 7 days before the first open.',
      (_, 'click_after_download') =>
        'The $network click came after the download had begun, so it cannot '
            'have caused it. This is how click injection looks.',
      (_, 'too_many_clicks') =>
        'More than 20 clicks on $network links from one browser in an hour.',
      (_, 'not_apple_ads') =>
        'Apple says no Apple ad brought it. On iPhone, Manba cannot see other '
            'networks yet, so one of them may have.',
      (_, 'apple_test_data') =>
        'A test build: Apple sent its sample answer, not a real ad.',
      (_, 'no_evidence') =>
        'The store never answered, so it counts as organic.',
      _ => reason ?? 'No reason was given.',
    };
  }

  String get _clickToOpen {
    final clicked = clickedAt;
    final opened = installedAt;
    if (clicked == null || opened == null) return '';
    final gap = opened.difference(clicked);
    if (gap.isNegative) return '';
    final text = gap.inMinutes < 1
        ? '${gap.inSeconds} seconds'
        : gap.inHours < 1
        ? '${gap.inMinutes} minutes'
        : gap.inDays < 1
        ? '${gap.inHours} hours'
        : '${gap.inDays} days';
    return ', $text before the first open';
  }
}

/// A tracking link. [token] is the end of its address.
class LinkItem {
  const LinkItem({
    required this.token,
    required this.accountId,
    this.name = '',
    this.network = '',
    this.campaign = '',
    this.adgroup = '',
    this.creative = '',
    this.label = '',
    this.deepPath = '',
    this.androidPackage = '',
    this.appStoreUrl = '',
    this.webUrl = '',
    this.status = 'active',
    this.createdAt,
  });

  factory LinkItem.fromMap(String token, Map<String, dynamic> data) {
    String text(String key) => asText(data[key]) ?? '';
    return LinkItem(
      token: token,
      accountId: text('accountId'),
      name: text('name'),
      network: text('network'),
      campaign: text('campaign'),
      adgroup: text('adgroup'),
      creative: text('creative'),
      label: text('label'),
      deepPath: text('deepPath'),
      androidPackage: text('androidPackage'),
      appStoreUrl: text('appStoreUrl'),
      webUrl: text('webUrl'),
      status: asText(data['status']) ?? 'active',
      createdAt: asDate(data['createdAt']),
    );
  }

  final String token;
  final String accountId;
  final String name;
  final String network;
  final String campaign;
  final String adgroup;
  final String creative;
  final String label;
  final String deepPath;
  final String androidPackage;
  final String appStoreUrl;
  final String webUrl;

  /// active, or archived: hidden from the list. Its address keeps working,
  /// because ads out there may still use it.
  final String status;
  final DateTime? createdAt;

  bool get isArchived => status == 'archived';

  /// What is stored, apart from the times. Empty options are left out.
  Map<String, String> toMap() => {
    'accountId': accountId,
    for (final MapEntry(:key, :value) in {
      'name': name,
      'network': network,
      'campaign': campaign,
      'adgroup': adgroup,
      'creative': creative,
      'label': label,
      'deepPath': deepPath,
      'androidPackage': androidPackage,
      'appStoreUrl': appStoreUrl,
      'webUrl': webUrl,
    }.entries)
      if (value.isNotEmpty) key: value,
    'status': status,
  };
}

/// Everything in a period, for the numbers.
class ReportData {
  const ReportData({
    this.clicks = const [],
    this.installs = const [],
    this.purchases = const [],
    this.isPartial = false,
  });

  final List<ClickItem> clicks;
  final List<InstallItem> installs;
  final List<EventItem> purchases;

  /// There was more than is read at once, so the numbers are too low.
  final bool isPartial;
}

/// A phone, as the SDK reported it. Every field can be missing.
class DeviceDetails {
  const DeviceDetails({
    this.id,
    this.os,
    this.osVersion,
    this.model,
    this.brand,
    this.isPhysical,
    this.language,
    this.timezone,
    this.timezoneOffsetMinutes,
    this.appVersion,
    this.appBuild,
    this.appId,
  });

  factory DeviceDetails.fromMap(Map<String, dynamic> device, [Object? app]) {
    final appMap = asMap(app ?? device['app']);
    final offset = device['tzOffset'];
    final physical = device['physical'];
    return DeviceDetails(
      id: asText(device['id']),
      os: asText(device['os']),
      osVersion: asText(device['osv']),
      model: asText(device['model']),
      brand: asText(device['brand']),
      isPhysical: physical is bool ? physical : null,
      language: asText(device['lang']),
      timezone: asText(device['tz']),
      timezoneOffsetMinutes: offset is int ? offset : null,
      appVersion: asText(appMap['v']),
      appBuild: asText(appMap['build']),
      appId: asText(appMap['id']),
    );
  }

  final String? id;
  final String? os;
  final String? osVersion;
  final String? model;
  final String? brand;
  final bool? isPhysical;
  final String? language;
  final String? timezone;
  final int? timezoneOffsetMinutes;
  final String? appVersion;
  final String? appBuild;
  final String? appId;

  /// "Android 15", or just "iOS" when the version is unknown.
  String? get osLabel {
    final name = os;
    if (name == null) return null;
    final version = osVersion;
    return version == null ? name : '$name $version';
  }

  /// "samsung SM-S921B", without repeating the brand when the model has it.
  String? get modelLabel {
    final m = model;
    final b = brand;
    if (m == null) return b;
    if (b == null || m.toLowerCase().contains(b.toLowerCase())) return m;
    return '$b $m';
  }

  /// "2.4.0 (240)".
  String? get appLabel {
    final v = appVersion;
    if (v == null) return null;
    final build = appBuild;
    return build == null ? v : '$v ($build)';
  }

  /// "UTC+03:00", computed from the offset the phone reported.
  String? get utcOffsetLabel {
    final minutes = timezoneOffsetMinutes;
    if (minutes == null) return null;
    final abs = minutes.abs();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'UTC${minutes < 0 ? '-' : '+'}${two(abs ~/ 60)}:${two(abs % 60)}';
  }

  /// Label and value rows for display. Missing details are left out.
  Map<String, Object?> get rows => {
    if (modelLabel != null) 'device': modelLabel,
    if (osLabel != null) 'os': osLabel,
    if (isPhysical != null)
      'physical': isPhysical! ? 'real device' : 'emulator',
    if (appLabel != null) 'app version': appLabel,
    if (appId != null) 'app id': appId,
    if (language != null) 'language': language,
    if (utcOffsetLabel != null)
      'time zone': timezone == null
          ? utcOffsetLabel
          : '$utcOffsetLabel ($timezone)',
    if (id != null) 'device id': id,
  };

  /// One line for a list subtitle: "Pixel 8 · Android 15".
  String get summary => [?modelLabel, ?osLabel].isEmpty
      ? '?'
      : [?modelLabel, ?osLabel].join(' · ');
}

class EventItem {
  const EventItem({
    required this.id,
    required this.type,
    required this.profileId,
    required this.anonId,
    this.name,
    this.identity,
    this.ts,
    this.props = const {},
    this.device = const DeviceDetails(),
    this.items = const [],
    this.session,
    this.sdk,
    this.accountId,
    this.source = const Source(),
  });

  factory EventItem.fromMap(String id, Map<String, dynamic> data) {
    final device = asMap(data['device']);
    final sdk = asMap(data['sdk']);
    return EventItem(
      id: id,
      type: asText(data['type']) ?? '?',
      name: asText(data['name']),
      profileId: asText(data['profileId']) ?? '',
      anonId: asText(data['anonId']) ?? '',
      identity: asText(data['identity']),
      ts: asDate(data['ts']),
      props: asMap(data['props']),
      device: DeviceDetails.fromMap(device, data['app']),
      items: [
        for (final item
            in data['items'] is List ? data['items'] as List : const [])
          if (item is Map) asMap(item),
      ],
      session: asText(data['session']),
      sdk: sdk.isEmpty ? null : '${sdk['name']} ${sdk['v']}',
      accountId: asText(data['accountId']),
      source: Source.fromMap(asMap(data['attr'])),
    );
  }

  final String id;
  final String type;
  final String? name;
  final String profileId;
  final String anonId;
  final String? identity;
  final DateTime? ts;
  final Map<String, dynamic> props;
  final DeviceDetails device;

  /// What was bought, for "Charged" events.
  final List<Map<String, dynamic>> items;
  final String? session;
  final String? sdk;
  final String? accountId;

  /// Where the install that sent it came from, as known at that moment.
  final Source source;

  String get title => name ?? (type == 'login' ? 'Login' : type);
}

/// One app. [id] is the account ID it passes to `Manba.init`.
class Project {
  const Project({required this.id, required this.name});

  final String id;
  final String name;
}

/// What a signed-in admin may see. The security rules enforce the same.
class Access {
  /// Every app.
  const Access.owner() : accounts = null;

  /// Only these apps.
  const Access.company(List<String> this.accounts);

  /// Null for the owner.
  final List<String>? accounts;

  bool get isOwner => accounts == null;
}

/// Reads an `admins` record. Null means this account is not an admin.
Access? accessFrom(Map<String, dynamic>? record) {
  if (record == null) return null;
  if (record['owner'] == true) return const Access.owner();
  final accounts = record['accounts'];
  return Access.company([
    if (accounts is List)
      for (final id in accounts)
        if (id is String && id.isNotEmpty) id,
  ]);
}

/// Named projects, plus account IDs seen in the data that have no name yet.
List<Project> mergeProjects(
  Map<String, String?> named,
  Iterable<String?> seenIds,
) {
  final names = {
    for (final MapEntry(:key, :value) in named.entries) key: value ?? key,
  };
  for (final id in seenIds) {
    if (id != null && id.isNotEmpty) names.putIfAbsent(id, () => id);
  }
  return [
    for (final MapEntry(:key, :value) in names.entries)
      Project(id: key, name: value),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

String? asText(Object? value) => value is String ? value : null;

DateTime? asDate(Object? value) => value is DateTime ? value.toLocal() : null;

Map<String, dynamic> asMap(Object? value) =>
    value is Map ? value.map((k, v) => MapEntry('$k', v)) : const {};
