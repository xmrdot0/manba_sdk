import 'package:flutter/material.dart';

import '../data/models.dart';

String formatTime(DateTime? time) {
  if (time == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

String formatValue(Object? value) => switch (value) {
  DateTime d => formatTime(d.toLocal()),
  List<Object?> l => l.map(formatValue).join(', '),
  _ => '$value',
};

/// Shows loading and error states, then the data.
class Loaded<T> extends StatelessWidget {
  const Loaded({super.key, required this.snapshot, required this.builder});

  final AsyncSnapshot<T> snapshot;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          // Selectable: Firestore puts "create index" links in its errors.
          child: SelectableText('Could not load: ${snapshot.error}'),
        ),
      );
    }
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    return builder(snapshot.data as T);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(padding: const EdgeInsets.all(24), child: Text(message)),
  );
}

/// Label and value rows. Values can be selected and copied.
class KeyValues extends StatelessWidget {
  const KeyValues(this.values, {super.key});

  final Map<String, Object?> values;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final MapEntry(:key, :value) in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 140,
                  child: Text(
                    key,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                Expanded(child: SelectableText(formatValue(value))),
              ],
            ),
          ),
      ],
    );
  }
}

/// One event that expands to show everything stored with it.
class EventTile extends StatelessWidget {
  const EventTile(this.event, {super.key, this.projectName});

  final EventItem event;

  /// Shown when events of several projects are listed together.
  final String? projectName;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      key: ValueKey(event.id),
      leading: Icon(event.type == 'login' ? Icons.login : Icons.bolt),
      title: Text(event.title),
      subtitle: Text(
        [
          ?projectName,
          event.identity ?? 'anonymous',
          ?event.source.network,
          event.device.summary,
          formatTime(event.ts),
        ].join(' · '),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.fromLTRB(56, 0, 16, 16),
      children: [
        KeyValues({
          for (final MapEntry(:key, :value) in event.props.entries)
            'props.$key': value,
          ...event.source.rows,
          ...event.device.rows,
          for (var i = 0; i < event.items.length; i++)
            'item ${i + 1}': event.items[i].entries
                .map((e) => '${e.key}: ${formatValue(e.value)}')
                .join(', '),
          if (event.session != null) 'session': event.session,
          'identity': event.identity ?? '—',
          'anonId': event.anonId,
          'eventId': event.id,
          'accountId': event.accountId ?? '—',
          'sdk': event.sdk ?? '—',
        }),
      ],
    );
  }
}

/// How an install was decided, in a colour and a word.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, back, ink) = switch (status) {
      'attributed' => (
        'Attributed',
        const Color(0xFFD6F0DD),
        const Color(0xFF14532D),
      ),
      'rejected' => (
        'Rejected',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      'pending' => (
        'Pending',
        const Color(0xFFFFE8B8),
        const Color(0xFF5C3D00),
      ),
      'existing' => (
        'Before Manba',
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      _ => ('Organic', scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label, style: TextStyle(color: ink, fontSize: 12)),
    );
  }
}
