import 'package:flutter/material.dart';

import '../data/admin_repository.dart';
import '../data/models.dart';
import '../widgets/common.dart';

const _pageSize = 100;

/// Installs as they arrive, each with why it was decided that way.
class InstallsScreen extends StatefulWidget {
  const InstallsScreen({
    super.key,
    required this.repository,
    required this.accountId,
    required this.projectNames,
  });

  final AdminRepository repository;
  final String? accountId;
  final Map<String, String> projectNames;

  @override
  State<InstallsScreen> createState() => _InstallsScreenState();
}

class _InstallsScreenState extends State<InstallsScreen> {
  int _limit = _pageSize;
  late Stream<List<InstallItem>> _installs = _watch();

  Stream<List<InstallItem>> _watch() => widget.repository.watchInstalls(
    accountId: widget.accountId,
    limit: _limit,
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<InstallItem>>(
      stream: _installs,
      builder: (context, snapshot) {
        // Keep the list while more rows load.
        if (!snapshot.hasData || snapshot.hasError) {
          return Loaded<List<InstallItem>>(
            snapshot: snapshot,
            builder: (_) => const SizedBox(),
          );
        }
        final installs = snapshot.data!;
        if (installs.isEmpty) return const EmptyState('No installs yet.');
        final hasMore = installs.length >= _limit;
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: installs.length + (hasMore ? 1 : 0),
          itemBuilder: (context, i) => i < installs.length
              ? _InstallTile(
                  installs[i],
                  projectName: widget.projectNames[installs[i].accountId],
                )
              : TextButton(
                  onPressed: () => setState(() {
                    _limit += _pageSize;
                    _installs = _watch();
                  }),
                  child: const Text('Load more'),
                ),
        );
      },
    );
  }
}

class _InstallTile extends StatelessWidget {
  const _InstallTile(this.install, {this.projectName});

  final InstallItem install;
  final String? projectName;

  @override
  Widget build(BuildContext context) {
    final source = install.source;
    return ExpansionTile(
      key: ValueKey(install.id),
      title: Row(
        children: [
          StatusChip(install.status),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              source.network == null
                  ? install.device.summary
                  : [?source.network, ?source.campaign].join(' / '),
            ),
          ),
        ],
      ),
      subtitle: Text(
        [
          ?projectName,
          if (source.network != null) install.device.summary,
          formatTime(install.installedAt),
        ].join(' · '),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        SelectableText(install.explanation),
        const SizedBox(height: 8),
        KeyValues({
          ...source.rows,
          if (install.clickedAt != null) 'clicked': install.clickedAt,
          if (install.downloadBeganAt != null)
            'download began': install.downloadBeganAt,
          'first open': install.installedAt,
          ...install.device.rows,
          'store referrer': ?install.referrer,
          'accountId': install.accountId ?? '—',
        }),
      ],
    );
  }
}
