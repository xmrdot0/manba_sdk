import 'models.dart';

/// The most clicks, installs and purchases read for one report, each.
/// Firestore's free plan allows 50,000 reads a day.
const reportLimit = 3000;

const optionalLinkFields = [
  'campaign',
  'adgroup',
  'creative',
  'label',
  'deepPath',
  'androidPackage',
  'appStoreUrl',
  'webUrl',
];

/// The collected data, and the links.
abstract interface class AdminRepository {
  /// What this signed-in account may see. Null if it is not an admin.
  Future<Access?> access(String uid);

  /// The apps to choose between.
  Future<List<Project>> projects(Access access);

  /// Everything from [since] on, read once. The newest [reportLimit] of each.
  ///
  /// A null [accountId] means all projects, here and below. Only the owner may
  /// leave it out: the security rules refuse it from a company admin.
  Future<ReportData> report(DateTime since, {String? accountId});

  /// Newest first, updating live. [name] filters by exact event name.
  Stream<List<EventItem>> watchEvents({
    String? accountId,
    String? name,
    int limit = 100,
  });

  /// Newest first, updating live.
  Stream<List<InstallItem>> watchInstalls({String? accountId, int limit = 100});

  /// All links of one app, newest first, archived ones too.
  Stream<List<LinkItem>> watchLinks(String accountId);

  Future<void> createLink(LinkItem link);

  /// Changes what later clicks get. Earlier clicks and installs keep theirs.
  Future<void> updateLink(LinkItem link);
}
