import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/admin_repository.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'link_editor.dart';

/// Links are opened on the site that serves this dashboard.
String linkUrl(String token) {
  final here = Uri.base;
  final site = here.isScheme('http') || here.isScheme('https')
      ? here.origin
      : 'https://localhost';
  return '$site/l/$token';
}

class LinksScreen extends StatefulWidget {
  const LinksScreen({
    super.key,
    required this.repository,
    required this.accountId,
  });

  final AdminRepository repository;
  final String? accountId;

  @override
  State<LinksScreen> createState() => _LinksScreenState();
}

class _LinksScreenState extends State<LinksScreen> {
  late final Stream<List<LinkItem>>? _links = switch (widget.accountId) {
    null => null,
    final id => widget.repository.watchLinks(id),
  };
  bool _showArchived = false;

  void _edit(LinkItem? link, List<LinkItem> all) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LinkEditor(
          repository: widget.repository,
          accountId: widget.accountId!,
          link: link,
          // The app is the same, so its store pages need no typing again.
          example: all.firstOrNull,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final links = _links;
    if (links == null) {
      return const EmptyState('Choose a project to see its links.');
    }
    return StreamBuilder<List<LinkItem>>(
      stream: links,
      builder: (context, snapshot) => Loaded<List<LinkItem>>(
        snapshot: snapshot,
        builder: (all) {
          final shown = [
            for (final link in all)
              if (_showArchived || !link.isArchived) link,
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  Text(
                    'Links',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  FilledButton.icon(
                    onPressed: () => _edit(null, all),
                    icon: const Icon(Icons.add),
                    label: const Text('New link'),
                  ),
                  FilterChip(
                    label: const Text('Show archived'),
                    selected: _showArchived,
                    onSelected: (on) => setState(() => _showArchived = on),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty)
                const EmptyState(
                  'No links yet. Make one for each ad, post or influencer.',
                ),
              for (final link in shown)
                ListTile(
                  key: ValueKey(link.token),
                  title: Text(link.name),
                  subtitle: Text(
                    [
                      link.network,
                      if (link.campaign.isNotEmpty) link.campaign,
                      linkUrl(link.token),
                      if (link.isArchived) 'archived',
                    ].join(' · '),
                  ),
                  onTap: () => _edit(link, all),
                  trailing: IconButton(
                    tooltip: 'Copy address',
                    icon: const Icon(Icons.copy),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(
                        ClipboardData(text: linkUrl(link.token)),
                      );
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Address copied.')),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
