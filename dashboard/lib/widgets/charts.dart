import 'package:flutter/material.dart';

const chartBlue = Color(0xFF257DE0);
const _mutedInk = Color(0xFF666666);
const _gridline = Color(0xFFE7E7E7);

/// The smallest 1, 2 or 5 times a power of ten that holds [value].
int niceCeiling(int value) {
  var scale = 1;
  while (true) {
    for (final step in const [2, 4, 10]) {
      if (value <= step * scale) return step * scale;
    }
    scale *= 10;
  }
}

/// Thin columns on one axis. Point at a column to read it.
class ColumnChart extends StatelessWidget {
  const ColumnChart({
    super.key,
    required this.values,
    required this.tooltips,
    required this.firstLabel,
    required this.lastLabel,
    this.height = 220,
  });

  final List<int> values;
  final List<String> tooltips;
  final String firstLabel;
  final String lastLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, color: _mutedInk);
    final top = niceCeiling(values.fold(0, (a, b) => a > b ? a : b));
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 48,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$top', style: style),
                    Text('${top ~/ 2}', style: style),
                    const Text('0', style: style),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Stack(
                  children: [
                    // In line with the middle of the labels.
                    const Positioned.fill(
                      top: 8,
                      bottom: 8,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [_Line(), _Line(), _Line()],
                      ),
                    ),
                    Positioned.fill(
                      top: 8,
                      bottom: 8,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < values.length; i++)
                            Expanded(child: _column(i, top)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 56),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(firstLabel, style: style),
              Text(lastLabel, style: style),
            ],
          ),
        ),
      ],
    );
  }

  Widget _column(int i, int top) {
    // The whole slot shows the tooltip, not only the thin column.
    return Tooltip(
      message: tooltips[i],
      child: ColoredBox(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: values[i] / top,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 24),
                decoration: const BoxDecoration(
                  color: chartBlue,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: double.infinity,
    height: 1,
    child: ColoredBox(color: _gridline),
  );
}
