import 'package:flutter/material.dart';

import '../data/admin_repository.dart';
import '../data/models.dart';
import 'events_screen.dart';
import 'installs_screen.dart';
import 'links_screen.dart';
import 'overview_screen.dart';
import 'report_cache.dart';
import 'sources_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repository,
    required this.access,
    required this.onSignOut,
  });

  final AdminRepository repository;
  final Access access;
  final VoidCallback onSignOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Kept here, so that switching pages doesn't read everything again.
  late final _reports = ReportCache(widget.repository);

  /// Null shows all projects, which only the owner can.
  late String? _accountId = widget.access.accounts?.first;
  late Future<List<Project>> _projects = _loadProjects();

  Future<List<Project>> _loadProjects() =>
      widget.repository.projects(widget.access);

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            // All the destinations don't fit a short window.
            scrollable: true,
            trailing: IconButton(
              tooltip: 'Sign out',
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout),
            ),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.dashboard),
                label: Text('Overview'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.hub),
                label: Text('Sources'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.link),
                label: Text('Links'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.install_mobile),
                label: Text('Installs'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.bolt),
                label: Text('Events'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: FutureBuilder<List<Project>>(
              future: _projects,
              builder: (context, snapshot) {
                final projects = snapshot.data ?? const <Project>[];
                // Names label rows only when several projects are mixed.
                final names = {
                  if (_accountId == null)
                    for (final project in projects) project.id: project.name,
                };
                return Column(
                  children: [
                    _ProjectPicker(
                      projects: projects,
                      showAll: widget.access.isOwner,
                      selected: _accountId,
                      error: snapshot.error,
                      onSelected: (id) => setState(() => _accountId = id),
                      onRefresh: () => setState(() {
                        _projects = _loadProjects();
                      }),
                    ),
                    Expanded(
                      // A new key restarts the screen's queries.
                      child: KeyedSubtree(
                        key: ValueKey((_index, _accountId)),
                        child: switch (_index) {
                          0 => OverviewScreen(
                            reports: _reports,
                            accountId: _accountId,
                          ),
                          1 => SourcesScreen(
                            reports: _reports,
                            accountId: _accountId,
                          ),
                          2 => LinksScreen(
                            repository: repository,
                            accountId: _accountId,
                          ),
                          3 => InstallsScreen(
                            repository: repository,
                            accountId: _accountId,
                            projectNames: names,
                          ),
                          _ => EventsScreen(
                            repository: repository,
                            accountId: _accountId,
                            projectNames: names,
                          ),
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectPicker extends StatelessWidget {
  const _ProjectPicker({
    required this.projects,
    required this.showAll,
    required this.selected,
    required this.error,
    required this.onSelected,
    required this.onRefresh,
  });

  final List<Project> projects;
  final bool showAll;
  final String? selected;
  final Object? error;
  final void Function(String? accountId) onSelected;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          DropdownMenu<String>(
            // The names arrive after the menu is first built, and it only
            // reads the selected one's name when it is created.
            key: ValueKey(projects.map((p) => p.name).join('\n')),
            width: 300,
            label: const Text('Project'),
            // Empty stands for all projects.
            initialSelection: selected ?? '',
            requestFocusOnTap: true,
            enableFilter: true,
            onSelected: (id) {
              if (id != null) onSelected(id.isEmpty ? null : id);
            },
            dropdownMenuEntries: [
              if (showAll)
                const DropdownMenuEntry(value: '', label: 'All projects'),
              for (final project in projects)
                DropdownMenuEntry(value: project.id, label: project.name),
            ],
          ),
          IconButton(
            tooltip: 'Reload projects',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
          ),
          if (error != null)
            Expanded(child: SelectableText('Could not load projects: $error')),
        ],
      ),
    );
  }
}
