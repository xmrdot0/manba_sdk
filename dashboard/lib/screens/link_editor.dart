import 'package:flutter/material.dart';

import '../data/admin_repository.dart';
import '../data/link_rules.dart';
import '../data/models.dart';
import 'links_screen.dart';

class LinkEditor extends StatefulWidget {
  const LinkEditor({
    super.key,
    required this.repository,
    required this.accountId,
    this.link,
    this.example,
  });

  final AdminRepository repository;
  final String accountId;

  /// Null makes a new one.
  final LinkItem? link;

  /// Gives a new link its store pages.
  final LinkItem? example;

  @override
  State<LinkEditor> createState() => _LinkEditorState();
}

class _LinkEditorState extends State<LinkEditor> {
  final _form = GlobalKey<FormState>();
  late final String _token = widget.link?.token ?? newLinkToken();
  late final Map<String, TextEditingController> _fields;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final link = widget.link?.toMap() ?? const {};
    final app = widget.link == null
        ? widget.example?.toMap() ?? const {}
        : link;
    _fields = {
      for (final key in ['name', 'network', ...optionalLinkFields])
        key: TextEditingController(
          text: switch (key) {
            'androidPackage' || 'appStoreUrl' || 'webUrl' => app[key],
            _ => link[key],
          },
        ),
    };
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String _text(String key) => _fields[key]!.text.trim();

  Future<void> _save({String? status}) async {
    if (!_form.currentState!.validate()) return;
    if ([
      'androidPackage',
      'appStoreUrl',
      'webUrl',
    ].every((key) => _text(key).isEmpty)) {
      setState(() => _error = 'Fill in at least one place to send people to.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final link = LinkItem(
      token: _token,
      accountId: widget.accountId,
      name: _text('name'),
      network: _text('network'),
      campaign: _text('campaign'),
      adgroup: _text('adgroup'),
      creative: _text('creative'),
      label: _text('label'),
      deepPath: _text('deepPath'),
      androidPackage: _text('androidPackage'),
      appStoreUrl: _text('appStoreUrl'),
      webUrl: _text('webUrl'),
      status: status ?? widget.link?.status ?? 'active',
    );
    try {
      await (widget.link == null
          ? widget.repository.createLink(link)
          : widget.repository.updateLink(link));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save: $error';
      });
    }
  }

  Widget _field(
    String key,
    String label, {
    String? help,
    String? Function(String text)? check,
    int max = 255,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey(key),
      controller: _fields[key],
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final text = (value ?? '').trim();
        if (text.length > max) return 'At most $max characters.';
        return check?.call(text);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final titles = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: Text(link == null ? 'New link' : link.name)),
      body: Form(
        key: _form,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SelectableText(linkUrl(_token)),
                const SizedBox(height: 4),
                const Text(
                  'An ad network can fill in the levels itself: add ?c=, g=, '
                  'cr= or label= to the address for the campaign, ad group, '
                  'creative or label.',
                ),
                const SizedBox(height: 24),
                _field(
                  'name',
                  'Name',
                  help: 'For you, in the list of links.',
                  check: LinkRules.required,
                  max: 200,
                ),
                _field(
                  'network',
                  'Network',
                  help:
                      'Who brings the user: TikTok, Snapchat, an influencer. '
                      'Always write it the same way.',
                  check: LinkRules.required,
                  max: 100,
                ),
                _field('campaign', 'Campaign (optional)'),
                _field('adgroup', 'Ad group (optional)'),
                _field('creative', 'Creative (optional)'),
                _field(
                  'label',
                  'Label (optional)',
                  help: 'Anything else, such as an influencer code.',
                ),
                Text('Where it leads', style: titles),
                const SizedBox(height: 12),
                _field(
                  'androidPackage',
                  'Android app ID',
                  check: LinkRules.androidPackage,
                  max: 200,
                ),
                _field(
                  'appStoreUrl',
                  'App Store page',
                  check: LinkRules.appStoreUrl,
                  max: 500,
                ),
                _field(
                  'webUrl',
                  'Web page (optional)',
                  help: 'For computers, and phones without a store page here.',
                  check: LinkRules.webUrl,
                  max: 1000,
                ),
                _field(
                  'deepPath',
                  'Screen in the app (optional)',
                  help: 'Opened when the app is ready, such as /offer/12.',
                  check: LinkRules.deepPath,
                  max: 500,
                ),
                if (link != null)
                  const Text(
                    'Changes apply to new clicks. Earlier clicks and installs '
                    'keep the source they had.',
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: SelectableText(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  children: [
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(link == null ? 'Create' : 'Save'),
                    ),
                    if (link != null)
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => _save(
                                status: link.isArchived ? 'active' : 'archived',
                              ),
                        child: Text(link.isArchived ? 'Restore' : 'Archive'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
