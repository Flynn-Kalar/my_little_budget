part of 'investments_screen.dart';

class _RealizedPnlCard extends StatelessWidget {
  const _RealizedPnlCard({required this.rows, required this.yearly});

  final List<RealizedPnL> rows;
  final bool yearly;

  @override
  Widget build(BuildContext context) {
    final totalPnl = rows.fold<int>(0, (sum, row) => sum + row.pnl);
    final totalSell = rows
        .where((row) => row.kind == RealizedKind.sell)
        .fold<int>(0, (sum, row) => sum + row.sellAmount);
    final totalDividend = rows
        .where((row) => row.kind == RealizedKind.dividend)
        .fold<int>(0, (sum, row) => sum + row.sellAmount);

    return _InvestmentCard(
      framed: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '실현손익',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _InlineMetric(
                  label: yearly ? '연간 실현손익' : '월간 실현손익',
                  amount: totalPnl,
                  color: totalPnl < 0
                      ? context.desktopExpense
                      : context.desktopIncome,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _InlineMetric(
                  label: '총 매도금액',
                  amount: totalSell,
                  color: context.desktopIncome,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _InlineMetric(
                  label: '총 배당금',
                  amount: totalDividend,
                  color: context.desktopWarning,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          if (rows.isEmpty)
            _EmptyState(
              message: yearly ? '이번 연도 실현손익 내역이 없습니다.' : '이번 달 실현손익 내역이 없습니다.',
            )
          else
            Column(
              children: [
                const _RealizedPnlHeader(),
                const Divider(height: 1),
                for (final row in rows) _RealizedPnlRow(row: row),
              ],
            ),
        ],
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  const _InlineMetric({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.desktopSelectedSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: context.desktopMuted)),
            SizedBox(height: 4),
            Text(
              formatKRW(amount),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RealizedPnlHeader extends StatelessWidget {
  const _RealizedPnlHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text('거래일')),
          Expanded(flex: 2, child: Text('종류')),
          Expanded(flex: 2, child: Text('종목명')),
          Expanded(flex: 2, child: Text('수량', textAlign: TextAlign.right)),
          Expanded(flex: 3, child: Text('매도/배당', textAlign: TextAlign.right)),
          Expanded(flex: 3, child: Text('원가', textAlign: TextAlign.right)),
          Expanded(flex: 3, child: Text('손익', textAlign: TextAlign.right)),
          Expanded(flex: 2, child: Text('수익률', textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}

class _RealizedPnlRow extends StatelessWidget {
  const _RealizedPnlRow({required this.row});

  final RealizedPnL row;

  @override
  Widget build(BuildContext context) {
    final side = row.kind == RealizedKind.sell ? 'sell' : 'dividend';
    final pnlColor = row.pnl < 0
        ? context.desktopExpense
        : context.desktopIncome;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text('${row.occurredOn} ${row.occurredTime}'),
          ),
          Expanded(flex: 2, child: _SidePill(side: side)),
          Expanded(
            flex: 2,
            child: Text(
              row.ticker,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              row.kind == RealizedKind.dividend
                  ? '-'
                  : _formatQuantity(row.quantity),
              textAlign: TextAlign.right,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(formatKRW(row.sellAmount), textAlign: TextAlign.right),
          ),
          Expanded(
            flex: 3,
            child: Text(formatKRW(row.costBasis), textAlign: TextAlign.right),
          ),
          Expanded(
            flex: 3,
            child: Text(
              formatKRW(row.pnl),
              textAlign: TextAlign.right,
              style: TextStyle(color: pnlColor, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              row.kind == RealizedKind.dividend
                  ? '-'
                  : _formatPercent(row.returnRate),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
