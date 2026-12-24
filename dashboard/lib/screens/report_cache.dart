import 'package:flutter/material.dart';

import '../data/admin_repository.dart';
import '../data/models.dart';
import '../widgets/common.dart';

const reportPeriods = [7, 30, 90];

/// Remembers what was read, because every read costs, and the period chosen,
/// which the screens share.
class ReportCache {
  ReportCache(this._repository);

  final AdminRepository _repository;
  final _loaded = <(String?, int), Future<ReportData>>{};
  int days = reportPeriods.first;

  Future<ReportData> load(String? accountId, {bool again = false}) {
    final key = (accountId, days);
    if (again) _loaded.remove(key);
    return _loaded[key] ??= _read(key);
  }

  Future<ReportData> _read((String?, int) key) async {
    final (accountId, days) = key;
    final now = DateTime.now();
    try {
      return await _repository.report(
        DateTime(now.year, now.month, now.day - days + 1),
        accountId: accountId,
      );
    } catch (_) {
      _loaded.remove(key); // So that opening the page again tries again.
      rethrow;
    }
  }
}

/// A title, the period, and what [builder] makes of the data.
class ReportView extends StatefulWidget {
  const ReportView({
    super.key,
    required this.title,
    required this.reports,
    required this.accountId,
    required this.builder,
  });

  final String title;
  final ReportCache reports;
  final String? accountId;
  final List<Widget> Function(ReportData data, int days) builder;

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  late Future<ReportData> _data = widget.reports.load(widget.accountId);

  void _reload({bool again = false}) => setState(() {
    _data = widget.reports.load(widget.accountId, again: again);
  });

  @override
  Widget build(BuildContext context) {
    final reports = widget.reports;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SegmentedButton<int>(
              segments: [
                for (final days in reportPeriods)
                  ButtonSegment(value: days, label: Text('$days days')),
              ],
              selected: {reports.days},
              onSelectionChanged: (picked) {
                reports.days = picked.single;
                _reload();
              },
            ),
            IconButton(
              tooltip: 'Read again',
              onPressed: () => _reload(again: true),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder<ReportData>(
          future: _data,
          builder: (context, snapshot) => Loaded<ReportData>(
            snapshot: snapshot,
            builder: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (data.isPartial)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.warning_amber),
                      title: Text(
                        'There is more than this page reads at once, so only '
                        'the newest $reportLimit clicks, installs and '
                        'purchases are counted. Choose a shorter period.',
                      ),
                    ),
                  ),
                ...widget.builder(data, reports.days),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
