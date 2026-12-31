part of 'stats_screen.dart';

class _CategoryAndTagDetailCard extends ConsumerWidget {
  const _CategoryAndTagDetailCard({
    required this.category,
    required this.categoryRows,
    required this.tagRows,
    required this.tagBreakdown,
    required this.selectedTag,
    required this.month,
  });

  final CategoryBreakdownRow category;
  final AsyncValue<List<TransactionRow>> categoryRows;
  final AsyncValue<List<TransactionRow>> tagRows;
  final AsyncValue<List<TagBreakdownRow>> tagBreakdown;
  final TagBreakdownRow? selectedTag;
  final String month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = parseMonthKey(
      (ref.watch(statementPeriodProvider).asData?.value ??
              const StatementPeriod())
          .displayMonth(month),
    );
    final effectiveTag = tagBreakdown.maybeWhen(
      data: (rows) => _effectiveSelectedTag(rows, selectedTag),
      orElse: () => null,
    );

    return _StatsCard(
      child: Column(
        children: [
          Row(
            children: [
              Spacer(),
              IconButton(
                tooltip: '상세 닫기',
                onPressed: () =>
                    ref.read(statsDetailPanelOpenProvider.notifier).state =
                        false,
                icon: Icon(Icons.close),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _DetailPane(
                  title:
                      '${d.year}-${d.month.toString().padLeft(2, '0')} ${category.categoryName} 상세',
                  leadingColor: _parseColor(
                    category.categoryColor,
                    context.desktopMuted,
                  ),
                  rows: categoryRows,
                  actions: StatsDetailActions(month: month, category: category),
                  emptyMessage: '선택한 카테고리의 지출 내역이 없습니다.',
                ),
              ),
              SizedBox(width: 20),
              Expanded(
                child: _DetailPane(
                  title: effectiveTag == null
                      ? '${category.categoryName} 태그 상세'
                      : '${effectiveTag.isUntagged ? effectiveTag.tagName : '#${effectiveTag.tagName}'} 상세',
                  leadingColor: _parseColor(
                    effectiveTag?.tagColor ?? '#94a3b8',
                    context.desktopMuted,
                  ),
                  rows: tagRows,
                  actions: effectiveTag == null
                      ? null
                      : StatsDetailActions(
                          month: month,
                          category: category,
                          tag: effectiveTag,
                          showBudget: false,
                        ),
                  emptyMessage: '선택한 태그의 지출 내역이 없습니다.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailPane extends StatelessWidget {
  const _DetailPane({
    required this.title,
    required this.leadingColor,
    required this.rows,
    required this.emptyMessage,
    this.actions,
  });

  final String title;
  final Color leadingColor;
  final AsyncValue<List<TransactionRow>> rows;
  final String emptyMessage;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return rows.when(
      data: (rows) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ColorDot(color: leadingColor),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          ?actions,
          if (rows.isEmpty)
            _EmptyState(message: emptyMessage)
          else
            Column(
              children: [
                const _CategoryDetailHeader(),
                const Divider(height: 1),
                for (final row in rows) _CategoryDetailRow(row: row),
              ],
            ),
        ],
      ),
      loading: () => const LinearProgressIndicator(minHeight: 3),
      error: (error, _) => _ErrorInline(message: error.toString()),
    );
  }
}

class _CategoryDetailHeader extends StatelessWidget {
  const _CategoryDetailHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text('날짜')),
          Expanded(flex: 4, child: Text('거래명/메모')),
          Expanded(flex: 3, child: Text('계좌')),
          Expanded(flex: 3, child: Text('태그')),
          Expanded(flex: 3, child: Text('금액', textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}

class _CategoryDetailRow extends StatelessWidget {
  const _CategoryDetailRow({required this.row});

  final TransactionRow row;

  @override
  Widget build(BuildContext context) {
    final title = row.memo?.trim().isNotEmpty == true
        ? row.memo!.trim()
        : row.categoryName ?? '거래';
    final tags = row.tags.map((tag) => '#${tag.name}').join(' ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(row.occurredOn)),
          Expanded(
            flex: 4,
            child: Text(title, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            flex: 3,
            child: Text(
              row.accountName ?? '-',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              tags.isEmpty ? '-' : tags,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              formatKRW(row.amount),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: context.desktopExpense,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
