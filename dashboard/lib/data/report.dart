import 'models.dart';

/// What the rows of a report stand for.
enum ReportLevel { network, campaign, link }

/// Clicks, installs and sales of one source.
class SourceRow {
  SourceRow(this.name, {this.isSource = true});

  final String name;

  /// False for organic installs and the like, which nobody paid for.
  final bool isSource;
  int clicks = 0;
  int installs = 0;

  /// Installs this source claimed and did not get.
  int rejected = 0;
  int purchases = 0;

  /// By currency: they cannot be added together.
  final revenue = <String, double>{};

  /// Installs per click, or null without clicks (Apple Ads has none here).
  double? get conversion => clicks == 0 ? null : installs / clicks;
}

/// The numbers of a period.
class Report {
  Report._(this.rows, this.installsByDay, this.data);

  /// [today] and the [days] before it, in this computer's time zone.
  factory Report.from(
    ReportData data, {
    ReportLevel level = ReportLevel.network,
    int days = 7,
    DateTime? now,
  }) {
    final sources = <String, SourceRow>{};
    final others = <String, SourceRow>{};

    SourceRow row(Source source) {
      final other = switch (source.status) {
        'organic' => 'Organic',
        'existing' => 'Before Manba',
        'pending' => 'Not decided yet',
        'rejected' => 'Rejected',
        // Clicks have no status, and events from before the first decision.
        null when source.network == null => 'Unknown',
        _ => null,
      };
      if (other != null) {
        return others.putIfAbsent(
          other,
          () => SourceRow(other, isSource: false),
        );
      }
      final name = _nameOf(source, level);
      return sources.putIfAbsent(name, () => SourceRow(name));
    }

    for (final click in data.clicks) {
      row(click.source).clicks++;
    }
    final installs = {for (final i in data.installs) i.id: i};
    for (final install in data.installs) {
      row(install.source).installs++;
      if (install.status == 'rejected' && install.source.network != null) {
        final name = _nameOf(install.source, level);
        sources.putIfAbsent(name, () => SourceRow(name)).rejected++;
      }
    }
    for (final purchase in data.purchases) {
      // The install knows best: a purchase can be made before the decision.
      final install = installs[purchase.device.id];
      final target = row(install?.source ?? purchase.source);
      target.purchases++;
      final amount = purchase.props['Amount'];
      if (amount is! num || !amount.isFinite) continue;
      final currency = asText(purchase.props['Currency'])?.toUpperCase() ?? '?';
      target.revenue[currency] =
          (target.revenue[currency] ?? 0) + amount.toDouble();
    }

    final today = _dayOf(now ?? DateTime.now());
    final byDay = {
      for (var i = days - 1; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i): 0,
    };
    for (final install in data.installs) {
      final at = install.installedAt;
      if (at == null || !install.isNew) continue;
      final day = _dayOf(at);
      if (byDay.containsKey(day)) byDay[day] = byDay[day]! + 1;
    }

    int bySize(SourceRow a, SourceRow b) {
      final installs = b.installs.compareTo(a.installs);
      return installs != 0 ? installs : b.clicks.compareTo(a.clicks);
    }

    return Report._(
      [
        ...sources.values.toList()..sort(bySize),
        ...others.values.toList()..sort(bySize),
      ],
      byDay,
      data,
    );
  }

  /// Paid sources first, then organic installs and the like.
  final List<SourceRow> rows;
  final Map<DateTime, int> installsByDay;
  final ReportData data;

  int get clicks => data.clicks.length;
  int get installs => data.installs.where((i) => i.isNew).length;
  int get purchases => data.purchases.length;

  int withStatus(String status) =>
      data.installs.where((i) => i.status == status).length;

  Map<String, double> get revenue {
    final total = <String, double>{};
    for (final row in rows) {
      for (final MapEntry(:key, :value) in row.revenue.entries) {
        total[key] = (total[key] ?? 0) + value;
      }
    }
    return total;
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  static String _nameOf(Source source, ReportLevel level) {
    final network = source.network ?? 'Unknown';
    return switch (level) {
      ReportLevel.network => network,
      ReportLevel.campaign => '$network / ${source.campaign ?? 'no campaign'}',
      ReportLevel.link => '$network / ${source.linkId ?? 'no link'}',
    };
  }
}

/// "1,250.50 SAR + 20.00 USD", or a dash.
String formatMoney(Map<String, double> amounts) {
  if (amounts.isEmpty) return '—';
  return [
    for (final MapEntry(:key, :value) in amounts.entries)
      '${_grouped(value)} $key',
  ].join(' + ');
}

String _grouped(double value) {
  final [whole, cents] = value.abs().toStringAsFixed(2).split('.');
  final grouped = whole.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '${value < 0 ? '-' : ''}$grouped.$cents';
}
