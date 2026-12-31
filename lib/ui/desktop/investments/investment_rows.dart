part of 'investments_screen.dart';

class _InvestmentRowsCard extends StatelessWidget {
  const _InvestmentRowsCard({
    required this.rows,
    required this.filterActive,
    required this.yearly,
  });

  final List<Investment> rows;
  final bool filterActive;
  final bool yearly;

  @override
  Widget build(BuildContext context) {
    return _InvestmentCard(
      framed: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            yearly ? '연간 투자 거래' : '월간 투자 거래',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          if (rows.isEmpty)
            _EmptyState(
              message: filterActive
                  ? '필터 결과가 없습니다.'
                  : yearly
                  ? '이번 연도 투자 거래가 없습니다.'
                  : '이번 달 투자 거래가 없습니다.',
            )
          else
            Column(
              children: [
                BulkSelectionToolbar(
                  entity: BulkEntity.investments,
                  items: [
                    for (final row in rows)
                      BulkItem(
                        row.id,
                        row.ticker,
                        '${row.occurredOn} · ${_sideLabel(row.side)} · ${formatKRW(row.totalAmount)}',
                      ),
                  ],
                ),
                const _InvestmentRowsHeader(),
                const Divider(height: 1),
                for (final row in rows) _InvestmentRow(row: row),
              ],
            ),
        ],
      ),
    );
  }
}

class _InvestmentRowsHeader extends StatelessWidget {
  const _InvestmentRowsHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text('일자')),
          Expanded(flex: 2, child: Text('구분')),
          Expanded(flex: 3, child: Text('종목')),
          Expanded(flex: 2, child: Text('수량', textAlign: TextAlign.right)),
          Expanded(flex: 3, child: Text('금액', textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}

class _InvestmentRow extends ConsumerWidget {
  const _InvestmentRow({required this.row});

  final Investment row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sideColor = _sideColor(context, row.side);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text('${row.occurredOn} ${row.occurredTime}'),
          ),
          Expanded(flex: 2, child: _SidePill(side: row.side)),
          Expanded(
            flex: 3,
            child: Text(
              row.ticker,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              row.side == 'dividend' ? '-' : _formatQuantity(row.quantity),
              textAlign: TextAlign.right,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              formatKRW(row.totalAmount),
              textAlign: TextAlign.right,
              style: TextStyle(color: sideColor, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 104,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  key: ValueKey('investment-edit-${row.id}'),
                  tooltip: '수정',
                  onPressed: () =>
                      _InvestmentCreateDialog.show(context, investment: row),
                  icon: Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  key: ValueKey('investment-delete-${row.id}'),
                  tooltip: '삭제',
                  onPressed: () => _confirmDeleteInvestment(context, ref, row),
                  icon: Icon(Icons.delete_outline, size: 18),
                  color: context.desktopExpense,
                ),
              ],
            ),
          ),
        ],
      ),
    ).bulkSelectable(BulkEntity.investments, row.id);
  }
}

Future<void> _confirmDeleteInvestment(
  BuildContext context,
  WidgetRef ref,
  Investment row,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('investment-delete-confirm-dialog'),
      title: Text('투자 거래 삭제'),
      content: Text('${row.ticker} ${_sideLabel(row.side)} 거래를 삭제할까요?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('취소'),
        ),
        FilledButton(
          key: const ValueKey('investment-delete-confirm-button'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('삭제'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  try {
    final linkedAccount = await ref.read(investmentAccountProvider.future);
    await ref.read(investmentsDaoProvider).deleteInvestment(row.id);
    if (!context.mounted) return;
    refreshInvestments(ref, accountId: linkedAccount?.id);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('투자 거래를 삭제했습니다.')));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('삭제에 실패했습니다: $e')));
  }
}

class _SidePill extends StatelessWidget {
  const _SidePill({required this.side});

  final String side;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _sideColor(context, side).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: _sideColor(context, side).withValues(alpha: 0.35),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _sideIcon(side),
                  size: 12,
                  color: _sideColor(context, side),
                ),
                SizedBox(width: 4),
                Text(
                  _sideLabel(side),
                  style: TextStyle(
                    color: _sideColor(context, side),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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
