import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manba_dashboard/data/admin_repository.dart';
import 'package:manba_dashboard/data/auth.dart';
import 'package:manba_dashboard/data/models.dart';
import 'package:manba_dashboard/screens/auth_gate.dart';

class FakeRepository implements AdminRepository {
  FakeRepository({this.admin = true, this.accounts});

  final bool admin;

  /// Null makes this the owner.
  final List<String>? accounts;
  final askedProjects = <String?>[];
  final created = <LinkItem>[];
  final updated = <LinkItem>[];
  Object? reportError;
  Object? saveError;
  bool isPartial = false;

  static final now = DateTime.now();
  static const source = Source(
    status: 'attributed',
    network: 'TikTok',
    campaign: 'ramadan_1',
  );
  static final install = InstallItem(
    id: 'd-1',
    accountId: 'ACC-SHOP',
    source: source,
    matchType: 'play_referrer',
    installedAt: now,
    clickedAt: now.subtract(const Duration(minutes: 3)),
    device: const DeviceDetails(id: 'd-1', os: 'android', model: 'Pixel 8'),
  );
  static final event = EventItem(
    id: 'e1',
    accountId: 'ACC-SHOP',
    type: 'event',
    name: 'Charged',
    profileId: 'a-1',
    anonId: 'a-1',
    ts: now,
    props: const {'Amount': 1250.5, 'Currency': 'SAR'},
    device: const DeviceDetails(id: 'd-1', os: 'android'),
    source: source,
  );
  static const link = LinkItem(
    token: 'tt1xabcd',
    accountId: 'ACC-SHOP',
    name: 'Ramadan video',
    network: 'TikTok',
    campaign: 'ramadan_1',
    androidPackage: 'com.shop.app',
  );

  @override
  Future<Access?> access(String uid) async {
    if (!admin) return null;
    final only = accounts;
    return only == null ? const Access.owner() : Access.company(only);
  }

  @override
  Future<List<Project>> projects(Access access) async => [
    for (final project in const [
      Project(id: 'ACC-SHOP', name: 'Shop app'),
      Project(id: 'ACC-FOOD', name: 'Food app'),
    ])
      if (access.accounts?.contains(project.id) ?? true) project,
  ];

  @override
  Future<ReportData> report(DateTime since, {String? accountId}) async {
    askedProjects.add(accountId);
    if (reportError case final error?) throw error;
    return ReportData(
      clicks: [for (var i = 0; i < 4; i++) const ClickItem(source: source)],
      installs: [install],
      purchases: [event],
      isPartial: isPartial,
    );
  }

  @override
  Stream<List<EventItem>> watchEvents({
    String? accountId,
    String? name,
    int limit = 100,
  }) => Stream.value([event]);

  @override
  Stream<List<InstallItem>> watchInstalls({
    String? accountId,
    int limit = 100,
  }) => Stream.value([install]);

  @override
  Stream<List<LinkItem>> watchLinks(String accountId) => Stream.value([link]);

  @override
  Future<void> createLink(LinkItem link) async {
    if (saveError case final error?) throw error;
    created.add(link);
  }

  @override
  Future<void> updateLink(LinkItem link) async => updated.add(link);
}

class FakeAuth implements AdminAuth {
  final _changes = StreamController<String?>.broadcast();
  String? _current;

  @override
  Stream<String?> get userId async* {
    yield _current;
    yield* _changes.stream;
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (password != 'right') throw const AuthFailure('Wrong password.');
    _changes.add(_current = 'uid-123');
  }

  @override
  Future<void> createAccount(String email, String password) =>
      signIn(email, password);

  @override
  Future<void> signOut() async => _changes.add(_current = null);
}

void main() {
  testWidgets('sign in, see the dashboard, sign out', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(auth: FakeAuth(), repository: FakeRepository()),
      ),
    );
    await tester.pumpAndSettle();
    final password = find.widgetWithText(TextField, 'Password');
    final signIn = find.widgetWithText(FilledButton, 'Sign in');
    await tester.enterText(password, 'wrong');
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text('Wrong password.'), findsOneWidget);

    await tester.enterText(password, 'right');
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text('New installs'), findsOneWidget);
    expect(find.text('1,250.50 SAR'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(signIn, findsOneWidget);
  });

  Future<void> open(
    WidgetTester tester,
    FakeRepository repository, [
    String? page,
  ]) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AdminGate(
          uid: 'uid-123',
          repository: repository,
          onSignOut: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (page == null) return;
    await tester.tap(find.text(page));
    await tester.pumpAndSettle();
  }

  testWidgets('a non-admin sees their ID and no data', (tester) async {
    final repository = FakeRepository(admin: false);
    await open(tester, repository);
    expect(find.text('uid-123'), findsOneWidget);
    expect(repository.askedProjects, isEmpty);
  });

  testWidgets("a company admin only ever asks for their own app", (
    tester,
  ) async {
    final repository = FakeRepository(accounts: ['ACC-FOOD']);
    await open(tester, repository);
    expect(repository.askedProjects, ['ACC-FOOD']);
  });

  testWidgets('sources: the numbers of each, read once', (tester) async {
    final repository = FakeRepository();
    await open(tester, repository, 'Sources');
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('25.0%'), findsOneWidget);
    expect(find.text('1,250.50 SAR'), findsOneWidget);
    await tester.tap(find.text('Campaign'));
    await tester.pumpAndSettle();
    expect(find.text('TikTok / ramadan_1'), findsOneWidget);
    expect(repository.askedProjects, [null]);

    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(repository.askedProjects, [null, null]);
  });

  testWidgets('a report that fails or is cut short says so', (tester) async {
    final repository = FakeRepository()..reportError = 'no index';
    await open(tester, repository);
    expect(find.text('Could not load: no index'), findsOneWidget);

    repository
      ..reportError = null
      ..isPartial = true;
    await tester.tap(find.byTooltip('Read again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose a shorter period'), findsOneWidget);
  });

  testWidgets('an install says why', (tester) async {
    await open(tester, FakeRepository(), 'Installs');
    expect(find.text('Attributed'), findsOneWidget);
    await tester.tap(find.text('TikTok / ramadan_1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 minutes before the first open'), findsOne);
  });

  testWidgets('events show their source', (tester) async {
    await open(tester, FakeRepository(), 'Events');
    expect(find.textContaining('TikTok'), findsOneWidget);
  });

  group('links', () {
    Future<void> openLinks(WidgetTester tester, FakeRepository r) =>
        open(tester, r, 'Links');

    testWidgets('need a project', (tester) async {
      await openLinks(tester, FakeRepository());
      expect(find.text('Choose a project to see its links.'), findsOneWidget);
    });

    testWidgets('make one: checked first, store page filled in', (
      tester,
    ) async {
      final repository = FakeRepository(accounts: ['ACC-SHOP']);
      await openLinks(tester, repository);
      await tester.tap(find.text('New link'));
      await tester.pumpAndSettle();
      final create = find.text('Create');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Fill this in.'), findsNWidgets(2));

      await tester.enterText(find.byKey(const ValueKey('name')), 'Eid');
      await tester.enterText(find.byKey(const ValueKey('network')), ' Snap ');
      await tester.enterText(find.byKey(const ValueKey('deepPath')), 'offer');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(repository.created, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('deepPath')), '/offer');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(repository.created.single.toMap(), {
        'accountId': 'ACC-SHOP',
        'name': 'Eid',
        'network': 'Snap',
        'deepPath': '/offer',
        'androidPackage': 'com.shop.app',
        'status': 'active',
      });
      expect(find.text('New link'), findsOneWidget);
    });

    testWidgets('a refusal keeps what was typed', (tester) async {
      final repository = FakeRepository(accounts: ['ACC-SHOP'])
        ..saveError = 'permission-denied';
      await openLinks(tester, repository);
      await tester.tap(find.text('New link'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('name')), 'Eid');
      await tester.enterText(find.byKey(const ValueKey('network')), 'Snap');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.textContaining('permission-denied'), findsOneWidget);
      expect(find.text('Eid'), findsOneWidget);
    });

    testWidgets('archive and copy', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      final repository = FakeRepository(accounts: ['ACC-SHOP']);
      await openLinks(tester, repository);
      await tester.tap(find.byTooltip('Copy address'));
      await tester.pumpAndSettle();
      expect(copied, endsWith('/l/tt1xabcd'));

      await tester.tap(find.text('Ramadan video'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      expect(repository.updated.single.isArchived, isTrue);
      expect(repository.updated.single.token, 'tt1xabcd');
    });
  });
}
