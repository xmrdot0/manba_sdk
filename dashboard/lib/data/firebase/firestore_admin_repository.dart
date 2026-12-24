import 'package:cloud_firestore/cloud_firestore.dart';

import '../admin_repository.dart';
import '../models.dart';

class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _events =>
      _db.collection('events');
  CollectionReference<Map<String, dynamic>> get _installs =>
      _db.collection('installs');
  CollectionReference<Map<String, dynamic>> get _links =>
      _db.collection('links');

  @override
  Future<Access?> access(String uid) async {
    final doc = await _db.doc('admins/$uid').get();
    return accessFrom(doc.data());
  }

  @override
  Future<List<Project>> projects(Access access) async {
    // A company admin may not list apps, only look up their own by ID.
    if (access.accounts case final accounts?) {
      final docs = await Future.wait([
        for (final id in accounts) _db.doc('projects/$id').get(),
      ]);
      return mergeProjects({
        for (final doc in docs) doc.id: asText(doc.data()?['name']),
      }, const []);
    }
    final (named, recent) = await (
      _db.collection('projects').get(),
      _db
          .collection('profiles')
          .orderBy('lastSeen', descending: true)
          .limit(500)
          .get(),
    ).wait;
    return mergeProjects(
      {for (final doc in named.docs) doc.id: asText(doc.data()['name'])},
      [for (final doc in recent.docs) asText(doc.data()['accountId'])],
    );
  }

  /// Filtering by project needs the indexes in
  /// `firebase/firestore.indexes.json`.
  Query<Map<String, dynamic>> _inProject(
    Query<Map<String, dynamic>> query,
    String? accountId,
  ) => accountId == null
      ? query
      : query.where('accountId', isEqualTo: accountId);

  @override
  Future<ReportData> report(DateTime since, {String? accountId}) async {
    Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> newest(
      Query<Map<String, dynamic>> query,
      String time,
    ) async {
      final snapshot = await _inProject(query, accountId)
          .where(time, isGreaterThanOrEqualTo: Timestamp.fromDate(since))
          .orderBy(time, descending: true)
          .limit(reportLimit)
          .get();
      return snapshot.docs;
    }

    final (clicks, installs, purchases) = await (
      newest(_db.collection('clicks'), 'ts'),
      newest(_installs, 'installedAt'),
      newest(_events.where('name', isEqualTo: 'Charged'), 'ts'),
    ).wait;
    return ReportData(
      clicks: [for (final d in clicks) ClickItem.fromMap(_plain(d.data()))],
      installs: [
        for (final d in installs) InstallItem.fromMap(d.id, _plain(d.data())),
      ],
      purchases: [
        for (final d in purchases) EventItem.fromMap(d.id, _plain(d.data())),
      ],
      isPartial: [
        clicks,
        installs,
        purchases,
      ].any((list) => list.length >= reportLimit),
    );
  }

  @override
  Stream<List<EventItem>> watchEvents({
    String? accountId,
    String? name,
    int limit = 100,
  }) {
    var query = _inProject(_events, accountId);
    if (name != null) query = query.where('name', isEqualTo: name);
    return _asEvents(query.orderBy('ts', descending: true).limit(limit));
  }

  @override
  Stream<List<InstallItem>> watchInstalls({
    String? accountId,
    int limit = 100,
  }) => _inProject(_installs, accountId)
      .orderBy('installedAt', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            InstallItem.fromMap(doc.id, _plain(doc.data())),
        ],
      );

  // ---- Links

  @override
  Stream<List<LinkItem>> watchLinks(String accountId) {
    // Sorted here, so that no extra index is needed.
    return _links.where('accountId', isEqualTo: accountId).snapshots().map((
      snapshot,
    ) {
      final now = DateTime.now();
      // No time yet: it was made a moment ago.
      return [
        for (final doc in snapshot.docs)
          LinkItem.fromMap(doc.id, _plain(doc.data())),
      ]..sort((a, b) => (b.createdAt ?? now).compareTo(a.createdAt ?? now));
    });
  }

  @override
  Future<void> createLink(LinkItem link) => _links.doc(link.token).set({
    ...link.toMap(),
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> updateLink(LinkItem link) {
    final fields = link.toMap();
    return _links.doc(link.token).update({
      ...fields,
      // Options that were cleared are really removed.
      for (final key in optionalLinkFields)
        if (!fields.containsKey(key)) key: FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<EventItem>> _asEvents(Query<Map<String, dynamic>> query) {
    return query.snapshots().map(
      (snapshot) => [
        for (final doc in snapshot.docs)
          EventItem.fromMap(doc.id, _plain(doc.data())),
      ],
    );
  }

  /// Replaces Firestore timestamps with [DateTime], so that the models and
  /// screens don't depend on Firestore.
  Map<String, dynamic> _plain(Map<String, dynamic> data) =>
      data.map((key, value) => MapEntry(key, _plainValue(value)));

  dynamic _plainValue(dynamic value) => switch (value) {
    Timestamp t => t.toDate(),
    Map<String, dynamic> m => _plain(m),
    List<dynamic> l => l.map(_plainValue).toList(),
    _ => value,
  };
}
