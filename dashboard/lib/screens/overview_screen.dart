import 'package:flutter/material.dart';

import '../data/report.dart';
import '../widgets/charts.dart';
import 'report_cache.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({
    super.key,
    required this.reports,
    required this.accountId,
  });

  final ReportCache reports;
  final String? accountId;

  @override
  Widget build(BuildContext context) {
    return ReportView(
      title: 'Overview',
      reports: reports,
      accountId: accountId,
      builder: (data, days) {
        final report = Report.from(data, days: days);
        final series = report.installsByDay.entries.toList();
        String date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatCard('Clicks', '${report.clicks}'),
              _StatCard('New installs', '${report.installs}'),
              _StatCard('From a source', '${report.withStatus('attributed')}'),
              _StatCard('Organic', '${report.withStatus('organic')}'),
              _StatCard(
                'Rejected as fraud',
                '${report.withStatus('rejected')}',
              ),
              _StatCard('Not decided yet', '${report.withStatus('pending')}'),
              _StatCard('Purchases', '${report.purchases}'),
              _StatCard('Revenue', formatMoney(report.revenue)),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'New installs per day',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ColumnChart(
            values: [for (final day in series) day.value],
            tooltips: [
              for (final day in series) '${date(day.key)}: ${day.value}',
            ],
            firstLabel: date(series.first.key),
            lastLabel: 'today',
          ),
        ];
      },
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
