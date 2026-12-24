import 'package:flutter/material.dart';

import '../data/report.dart';
import '../widgets/common.dart';
import 'report_cache.dart';

/// Which source brought what.
class SourcesScreen extends StatefulWidget {
  const SourcesScreen({
    super.key,
    required this.reports,
    required this.accountId,
  });

  final ReportCache reports;
  final String? accountId;

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  ReportLevel _level = ReportLevel.network;

  @override
  Widget build(BuildContext context) {
    return ReportView(
      title: 'Sources',
      reports: widget.reports,
      accountId: widget.accountId,
      builder: (data, days) {
        final rows = Report.from(data, level: _level, days: days).rows;
        return [
          SegmentedButton<ReportLevel>(
            segments: const [
              ButtonSegment(value: ReportLevel.network, label: Text('Network')),
              ButtonSegment(
                value: ReportLevel.campaign,
                label: Text('Campaign'),
              ),
              ButtonSegment(value: ReportLevel.link, label: Text('Link')),
            ],
            selected: {_level},
            onSelectionChanged: (picked) =>
                setState(() => _level = picked.single),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            const EmptyState('No clicks, installs or purchases in this period.')
          else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Source')),
                  DataColumn(label: Text('Clicks'), numeric: true),
                  DataColumn(label: Text('Installs'), numeric: true),
                  DataColumn(label: Text('Conversion'), numeric: true),
                  DataColumn(label: Text('Rejected'), numeric: true),
                  DataColumn(label: Text('Purchases'), numeric: true),
                  DataColumn(label: Text('Revenue'), numeric: true),
                ],
                rows: [for (final row in rows) _row(context, row)],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Everything here happened in the period: a purchase counts on '
              'the day it was made, for the source of its install, however '
              'long ago that was. Conversion is installs divided by clicks. '
              'On iPhone only Apple Ads can be seen, so installs from other '
              'networks appear as organic.',
            ),
          ],
        ];
      },
    );
  }

  DataRow _row(BuildContext context, SourceRow row) {
    final conversion = row.conversion;
    final quiet = row.isSource
        ? null
        : TextStyle(color: Theme.of(context).colorScheme.outline);
    DataCell cell(String text) => DataCell(Text(text, style: quiet));
    return DataRow(
      cells: [
        cell(row.name),
        cell(row.isSource ? '${row.clicks}' : '—'),
        cell('${row.installs}'),
        cell(
          conversion == null
              ? '—'
              : '${(conversion * 100).toStringAsFixed(1)}%',
        ),
        cell(row.isSource ? '${row.rejected}' : '—'),
        cell('${row.purchases}'),
        cell(formatMoney(row.revenue)),
      ],
    );
  }
}
