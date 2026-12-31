part of 'stats_screen.dart';

class _ExpenseBreakdownCard extends ConsumerWidget {
  const _ExpenseBreakdownCard({
    required this.rows,
    required this.tagRows,
    required this.netAmount,
    required this.selectedCategoryId,
    required this.selectedTag,
  });

  final List<CategoryBreakdownRow> rows;
  final AsyncValue<List<TagBreakdownRow>> tagRows;
  final int? netAmount;
  final int? selectedCategoryId;
  final TagBreakdownRow? selectedTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = rows.fold<int>(0, (sum, row) => sum + row.total);
    final maxCategoryTotal = rows.fold<int>(
      0,
      (max, row) => row.total > max ? row.total : max,
    );

    return _StatsCard(
      child: rows.isEmpty
          ? const _EmptyState(message: '선택한 월에 지출 내역이 없습니다.')
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _CategoryBreakdownPane(
                    rows: rows,
                    total: total,
                    maxCategoryTotal: maxCategoryTotal,
                    netAmount: netAmount,
                    selectedCategoryId: selectedCategoryId,
                  ),
                ),
                SizedBox(width: 20),
                Expanded(
                  child: tagRows.when(
                    data: (rows) =>
                        _TagBreakdownPane(rows: rows, selectedTag: selectedTag),
                    loading: () => const LinearProgressIndicator(minHeight: 3),
                    error: (error, _) =>
                        _ErrorInline(message: error.toString()),
                  ),
                ),
              ],
            ),
    );
  }
}

class _CategoryBreakdownPane extends ConsumerWidget {
  const _CategoryBreakdownPane({
    required this.rows,
    required this.total,
    required this.maxCategoryTotal,
    required this.netAmount,
    required this.selectedCategoryId,
  });

  final List<CategoryBreakdownRow> rows;
  final int total;
  final int maxCategoryTotal;
  final int? netAmount;
  final int? selectedCategoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '카테고리별',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: _CategoryDonutChart(
            rows: rows,
            total: total,
            netAmount: netAmount,
          ),
        ),
        SizedBox(height: 10),
        for (final row in rows)
          _BreakdownRow(
            key: ValueKey('desktop-stats-category-${row.categoryId}'),
            row: row,
            total: total,
            maxTotal: maxCategoryTotal,
            selected: selectedCategoryId == row.categoryId,
            onTap: () {
              final current = ref.read(statsSelectedCategoryProvider);
              ref.read(statsSelectedCategoryProvider.notifier).state =
                  current?.categoryId == row.categoryId ? null : row;
              ref.read(statsSelectedTagProvider.notifier).state = null;
              ref.read(statsDetailPanelOpenProvider.notifier).state = true;
            },
          ),
      ],
    );
  }
}

class _TagBreakdownPane extends ConsumerWidget {
  const _TagBreakdownPane({required this.rows, required this.selectedTag});

  final List<TagBreakdownRow> rows;
  final TagBreakdownRow? selectedTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = rows.fold<int>(0, (sum, row) => sum + row.total);
    final maxTotal = rows.fold<int>(
      0,
      (max, row) => row.total > max ? row.total : max,
    );
    final effectiveTag = _effectiveSelectedTag(rows, selectedTag);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '태그별',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 12),
        if (rows.isEmpty)
          const _EmptyState(message: '선택한 카테고리에 태그가 붙은 지출 내역이 없습니다.')
        else ...[
          SizedBox(
            height: 220,
            child: _TagDonutChart(rows: rows, total: total),
          ),
          SizedBox(height: 10),
          for (final row in rows)
            _TagBreakdownRow(
              key: ValueKey(
                'desktop-stats-tag-${row.isUntagged ? 'untagged' : row.tagId}',
              ),
              row: row,
              total: total,
              maxTotal: maxTotal,
              selected: _sameTag(row, effectiveTag),
              onTap: () {
                ref.read(statsSelectedTagProvider.notifier).state = row;
                ref.read(statsDetailPanelOpenProvider.notifier).state = true;
              },
            ),
        ],
      ],
    );
  }
}

class _CategoryDonutChart extends StatelessWidget {
  const _CategoryDonutChart({
    required this.rows,
    required this.total,
    required this.netAmount,
  });

  final List<CategoryBreakdownRow> rows;
  final int total;
  final int? netAmount;

  @override
  Widget build(BuildContext context) {
    if (total == 0) return const SizedBox.shrink();
    return Stack(
      alignment: Alignment.center,
      children: [
        PieChart(
          PieChartData(
            centerSpaceRadius: 68,
            sectionsSpace: 2,
            startDegreeOffset: -90,
            sections: [
              for (final row in rows.take(8))
                PieChartSectionData(
                  value: row.total.toDouble(),
                  color: _parseColor(row.categoryColor, context.desktopMuted),
                  radius: 28,
                  showTitle: false,
                ),
            ],
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '총 지출',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.desktopMuted, fontSize: 12),
            ),
            SizedBox(height: 4),
            SizedBox(
              width: 116,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatKRW(total),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: context.desktopExpense,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            SizedBox(height: 5),
            Text(
              '순액',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.desktopMuted, fontSize: 12),
            ),
            SizedBox(height: 2),
            SizedBox(
              width: 116,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  netAmount == null ? '-' : formatKRW(netAmount!),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: netAmount == null || netAmount! >= 0
                        ? context.desktopIncome
                        : context.desktopExpense,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TagDonutChart extends StatelessWidget {
  const _TagDonutChart({required this.rows, required this.total});

  final List<TagBreakdownRow> rows;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total == 0) return const SizedBox.shrink();
    return Stack(
      alignment: Alignment.center,
      children: [
        PieChart(
          PieChartData(
            centerSpaceRadius: 68,
            sectionsSpace: 2,
            startDegreeOffset: -90,
            sections: [
              for (final row in rows.take(8))
                PieChartSectionData(
                  value: row.total.toDouble(),
                  color: _parseColor(row.tagColor, context.desktopMuted),
                  radius: 28,
                  showTitle: false,
                ),
            ],
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '태그 합계',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.desktopMuted, fontSize: 12),
            ),
            SizedBox(height: 4),
            SizedBox(
              width: 116,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatKRW(total),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: context.desktopExpense,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.row,
    required this.total,
    required this.maxTotal,
    required this.selected,
    required this.onTap,
  });

  final CategoryBreakdownRow row;
  final int total;
  final int maxTotal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final percent = total == 0 ? 0 : (row.total * 100 / total).round();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? context.desktopSelectedSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                _ColorDot(
                  color: _parseColor(row.categoryColor, context.desktopMuted),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    row.categoryName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(width: 10),
                _PercentPill(
                  percent: percent,
                  weight: maxTotal == 0 ? 0 : row.total / maxTotal,
                  color: _parseColor(row.categoryColor, context.desktopMuted),
                ),
                SizedBox(width: 12),
                SizedBox(
                  width: 112,
                  child: Text(
                    formatKRW(row.total),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TagBreakdownRow extends StatelessWidget {
  const _TagBreakdownRow({
    super.key,
    required this.row,
    required this.total,
    required this.maxTotal,
    required this.selected,
    required this.onTap,
  });

  final TagBreakdownRow row;
  final int total;
  final int maxTotal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final percent = total == 0 ? 0 : (row.total * 100 / total).round();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? context.desktopSelectedSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                _ColorDot(
                  color: _parseColor(row.tagColor, context.desktopMuted),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    row.isUntagged ? row.tagName : '#${row.tagName}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(width: 10),
                _PercentPill(
                  percent: percent,
                  weight: maxTotal == 0 ? 0 : row.total / maxTotal,
                  color: _parseColor(row.tagColor, context.desktopMuted),
                ),
                SizedBox(width: 12),
                SizedBox(
                  width: 112,
                  child: Text(
                    formatKRW(row.total),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PercentPill extends StatelessWidget {
  const _PercentPill({
    required this.percent,
    required this.weight,
    required this.color,
  });

  final int percent;
  final double weight;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clamped = weight.clamp(0.0, 1.0);
    return SizedBox(
      width: 64,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Container(
            height: 22,
            decoration: BoxDecoration(
              color: context.desktopSelectedSurface,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          FractionallySizedBox(
            widthFactor: clamped,
            child: Container(
              height: 22,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Center(
            child: Text(
              '$percent%',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

TagBreakdownRow? _effectiveSelectedTag(
  List<TagBreakdownRow> rows,
  TagBreakdownRow? selected,
) {
  if (rows.isEmpty) return null;
  if (selected == null) return rows.first;
  for (final row in rows) {
    if (_sameTag(row, selected)) return row;
  }
  return rows.first;
}

bool _sameTag(TagBreakdownRow? a, TagBreakdownRow? b) {
  if (a == null || b == null) return false;
  return a.isUntagged == b.isUntagged && a.tagId == b.tagId;
}
