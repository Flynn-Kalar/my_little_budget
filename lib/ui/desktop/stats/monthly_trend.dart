part of 'stats_screen.dart';

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.rows});
  final List<MonthlyTrendRow> rows;

  @override
  Widget build(BuildContext context) {
    final totalIncome = rows.fold<int>(0, (sum, row) => sum + row.income);
    final totalExpense = rows.fold<int>(0, (sum, row) => sum + row.expense);
    final totalNet = totalIncome - totalExpense;
    return _StatsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '최근 12개월 추세',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '단위: 만원',
                style: TextStyle(color: context.desktopMuted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _TrendLegend(label: '수입', color: context.desktopIncome),
                        const SizedBox(width: 14),
                        _TrendLegend(
                          label: '지출',
                          color: context.desktopExpense,
                        ),
                        const SizedBox(width: 14),
                        _TrendLegend(
                          label: '순액',
                          color: _trendNetColor(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      key: const ValueKey('desktop-trend-chart'),
                      height: 180,
                      child: rows.isEmpty
                          ? const _EmptyState(message: '최근 12개월 거래 내역이 없습니다.')
                          : _TrendChart(rows: rows),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                key: const ValueKey('desktop-trend-totals'),
                width: 200,
                child: Column(
                  children: [
                    _TrendSummaryTile(
                      label: '수입',
                      amount: totalIncome,
                      color: context.desktopIncome,
                      icon: Icons.south,
                    ),
                    const SizedBox(height: 8),
                    _TrendSummaryTile(
                      label: '지출',
                      amount: totalExpense,
                      color: context.desktopExpense,
                      icon: Icons.north,
                    ),
                    const SizedBox(height: 8),
                    _TrendSummaryTile(
                      label: '순액',
                      amount: totalNet,
                      color: totalNet < 0
                          ? context.desktopExpense
                          : _trendNetColor(context),
                      icon: Icons.bar_chart,
                      signed: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 16),
            _TrendTable(rows: rows),
          ],
        ],
      ),
    );
  }
}

class _TrendLegend extends StatelessWidget {
  const _TrendLegend({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(color: context.desktopMuted, fontSize: 12)),
    ],
  );
}

const int _axisStep = 500000;

int _axisMax(List<MonthlyTrendRow> rows) {
  final maxValue = rows.fold<int>(0, (max, row) {
    final rowMax = [
      row.income,
      row.expense,
      row.net > 0 ? row.net : 0,
    ].reduce((a, b) => a > b ? a : b);
    return rowMax > max ? rowMax : max;
  });
  if (maxValue <= 0) return _axisStep;
  return ((maxValue + _axisStep - 1) ~/ _axisStep) * _axisStep;
}

int _axisMin(List<MonthlyTrendRow> rows) {
  final minNet = rows.fold<int>(0, (min, row) => row.net < min ? row.net : min);
  if (minNet >= 0) return 0;
  return ((minNet - _axisStep + 1) ~/ _axisStep) * _axisStep;
}

String _axisLabel(double value) => '${value.round() ~/ 10000}';

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.rows});

  final List<MonthlyTrendRow> rows;

  @override
  Widget build(BuildContext context) {
    final minY = _axisMin(rows);
    final maxY = _axisMax(rows);

    return LineChart(
      LineChartData(
        minY: minY.toDouble(),
        maxY: maxY.toDouble(),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xFF30364E),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (spots) {
              return [
                for (final spot in spots)
                  _trendTooltipItem(context, rows, spot),
              ];
            },
          ),
        ),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: _axisStep.toDouble(),
          getDrawingHorizontalLine: (_) =>
              FlLine(color: context.desktopBorder, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: _axisStep.toDouble(),
              getTitlesWidget: (value, meta) {
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    _axisLabel(value),
                    style: TextStyle(color: context.desktopMuted, fontSize: 10),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= rows.length) {
                  return const SizedBox.shrink();
                }
                final date = parseMonthKey(rows[index].month);
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    '${index == 0 || date.month == 1 ? '${date.year}년\n' : ''}${date.month}월',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.desktopMuted, fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          _lineData(context, rows, (row) => row.income, context.desktopIncome),
          _lineData(
            context,
            rows,
            (row) => row.expense,
            context.desktopExpense,
          ),
          _lineData(context, rows, (row) => row.net, _trendNetColor(context)),
        ],
      ),
    );
  }

  LineChartBarData _lineData(
    BuildContext context,
    List<MonthlyTrendRow> rows,
    int Function(MonthlyTrendRow row) read,
    Color color,
  ) {
    return LineChartBarData(
      isCurved: false,
      color: color,
      barWidth: 2,
      dotData: FlDotData(
        show: true,
        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
          radius: 3,
          color: color,
          strokeWidth: 2,
          strokeColor: context.desktopSurface,
        ),
      ),
      belowBarData: BarAreaData(show: false),
      spots: [
        for (var i = 0; i < rows.length; i++)
          FlSpot(i.toDouble(), read(rows[i]).toDouble()),
      ],
    );
  }
}

LineTooltipItem _trendTooltipItem(
  BuildContext context,
  List<MonthlyTrendRow> rows,
  LineBarSpot spot,
) {
  final index = spot.x.toInt();
  final safeIndex = index.clamp(0, rows.length - 1);
  final row = rows[safeIndex];
  final label = switch (spot.barIndex) {
    0 => '수입',
    1 => '지출',
    _ => '순액',
  };
  final amount = switch (spot.barIndex) {
    0 => row.income,
    1 => row.expense,
    _ => row.net,
  };
  final color = switch (spot.barIndex) {
    0 => context.desktopIncome,
    1 => context.desktopExpense,
    _ => _trendNetColor(context),
  };
  return LineTooltipItem(
    spot.barIndex == 0
        ? '${parseMonthKey(row.month).year}년 ${parseMonthKey(row.month).month}월\n'
        : '',
    const TextStyle(
      color: Colors.white,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
    children: [
      TextSpan(
        text: '● ',
        style: TextStyle(color: color),
      ),
      TextSpan(text: '$label  ${formatKRW(amount)}'),
    ],
  );
}

Color _trendNetColor(BuildContext context) {
  return context.desktopAccent;
}

class _TrendSummaryTile extends StatelessWidget {
  const _TrendSummaryTile({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
    this.signed = false,
  });
  final String label;
  final int amount;
  final Color color;
  final IconData icon;
  final bool signed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .07),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(color: context.desktopMuted, fontSize: 12),
              ),
              const SizedBox(height: 3),
              Tooltip(
                message: formatKRW(amount),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${signed && amount > 0 ? '+' : ''}${formatKRW(amount)}',
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TrendTable extends StatelessWidget {
  const _TrendTable({required this.rows});
  final List<MonthlyTrendRow> rows;

  @override
  Widget build(BuildContext context) {
    final format = NumberFormat('#,##0.####', 'ko_KR');
    String amount(int value) => format.format(value / 10000);
    final style = DefaultTextStyle.of(context).style.copyWith(fontSize: 12);
    var columnWidth = 72.0;
    for (final row in rows) {
      var width = 72.0;
      final date = parseMonthKey(row.month);
      for (final value in [
        '${date.year}.${date.month.toString().padLeft(2, '0')}',
        amount(row.income),
        amount(row.expense),
        amount(row.net),
      ]) {
        final painter = TextPainter(
          text: TextSpan(
            text: value,
            style: style.copyWith(fontWeight: FontWeight.w700),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        if (painter.width + 20 > width) width = painter.width + 20;
        painter.dispose();
      }
      if (width > columnWidth) columnWidth = width;
    }
    Widget cell(
      String text, {
      Color? color,
      bool bold = false,
      String? tooltip,
    }) {
      final content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          style: style.copyWith(
            color: color,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      );
      return tooltip == null
          ? content
          : Tooltip(message: tooltip, child: content);
    }

    TableRow values(
      String label,
      int Function(MonthlyTrendRow) read,
      Color color,
    ) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: _TrendLegend(label: label, color: color),
        ),
        for (final row in rows)
          cell(
            amount(read(row)),
            color: label == '순액' && read(row) < 0
                ? context.desktopExpense
                : null,
            tooltip: '${row.month} $label ${formatKRW(read(row))}',
          ),
      ],
    );
    return DesktopSection(
      minWidth: 64 + columnWidth * rows.length,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Table(
          key: const ValueKey('desktop-trend-monthly-table'),
          defaultColumnWidth: const FlexColumnWidth(),
          columnWidths: const {0: FixedColumnWidth(64)},
          border: TableBorder.all(
            color: context.desktopBorder.withValues(alpha: .65),
            width: .6,
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: context.desktopSelectedSurface.withValues(alpha: .55),
              ),
              children: [
                cell('구분', color: context.desktopMuted, bold: true),
                for (final row in rows)
                  cell(
                    '${parseMonthKey(row.month).year}.${parseMonthKey(row.month).month.toString().padLeft(2, '0')}',
                    color: context.desktopMuted,
                    bold: true,
                  ),
              ],
            ),
            values('수입', (row) => row.income, context.desktopIncome),
            values('지출', (row) => row.expense, context.desktopExpense),
            values('순액', (row) => row.net, _trendNetColor(context)),
          ],
        ),
      ),
    );
  }
}
