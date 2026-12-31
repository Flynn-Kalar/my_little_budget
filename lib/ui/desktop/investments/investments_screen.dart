import '../../shared/investment_quantity_field.dart';
import '../../../features/settings/statement_period.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/date.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../data/providers.dart';
import '../../../features/investments/cost_basis.dart';
import '../../../features/investments/quantity_precision.dart';
import '../../../features/investments/validation.dart';
import 'package:my_little_budget/features/investments/providers.dart';
import '../../shared/amount_input_formatter.dart';
import '../page_back_button.dart';
import '../desktop_section.dart';
import 'widgets/investment_summary_card.dart';
import 'widgets/investment_portfolio_table.dart';
import '../../shared/bulk_manage_button.dart';

part 'holding_inline_form.dart';
part 'investment_rows.dart';
part 'realized_pnl.dart';
part 'investment_create_dialog.dart';

final _desktopHoldingsProvider =
    FutureProvider.autoDispose<List<CurrentHolding>>((ref) async {
      final accountId = ref.watch(
        investmentFilterProvider.select((f) => f.accountId),
      );
      final dao = ref.watch(investmentsDaoProvider);
      final all = await ref.watch(currentHoldingsProvider.future);
      if (accountId == null) return all;
      return dao.listCurrentHoldings(accountId: accountId);
    });

class InvestmentsScreen extends ConsumerStatefulWidget {
  const InvestmentsScreen({super.key});

  @override
  ConsumerState<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends ConsumerState<InvestmentsScreen> {
  bool _yearly = false;
  int _tab = 0;
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(investmentMonthProvider);
    final account = ref.watch(investmentAccountProvider);
    final summary = _yearly
        ? ref.watch(investmentYearlySummaryProvider(_year))
        : ref.watch(investmentMonthlySummaryProvider);
    final holdings = ref.watch(_desktopHoldingsProvider);
    final rows = _yearly
        ? ref.watch(investmentYearlyRowsProvider(_year))
        : ref.watch(investmentRowsProvider);
    final realizedPnl = _yearly
        ? ref.watch(investmentYearlyRealizedPnlProvider(_year))
        : ref.watch(realizedPnlProvider);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: SingleChildScrollView(
          key: const ValueKey('desktop-investments-scroll'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DesktopSection(
                minWidth: 840,
                child: Row(
                  children: [
                    const PageBackButton(),
                    const Text(
                      '투자',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    _InvestmentPeriodNav(
                      yearly: _yearly,
                      month: month,
                      year: _year,
                      onModeChanged: (yearly) => setState(() {
                        _yearly = yearly;
                        if (yearly) {
                          _year = parseMonthKey(
                            (ref.read(statementPeriodProvider).asData?.value ??
                                    const StatementPeriod())
                                .displayMonth(month),
                          ).year;
                        }
                      }),
                      onMonthChanged: (value) =>
                          ref.read(investmentMonthProvider.notifier).state =
                              value,
                      onYearChanged: (value) => setState(() => _year = value),
                    ),
                    const SizedBox(width: 20),
                    const _AddInvestmentButton(),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              summary.when(
                data: (value) => DesktopSection(
                  minWidth: 800,
                  child: InvestmentSummaryCard(summary: value),
                ),
                loading: () => const _InvestmentCard(
                  child: LinearProgressIndicator(minHeight: 3),
                ),
                error: (error, _) => _ErrorCard(message: error.toString()),
              ),
              const SizedBox(height: 20),
              _InvestmentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DesktopSection(
                      minWidth: 480,
                      child: Row(
                        children: [
                          for (final (index, title) in [
                            (0, '보유 종목'),
                            (1, '거래 내역'),
                            (2, '실현손익'),
                          ])
                            SizedBox(
                              width: 160,
                              child: InkWell(
                                key: ValueKey('desktop-investments-tab-$index'),
                                onTap: () => setState(() => _tab = index),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 18,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        width: 3,
                                        color: _tab == index
                                            ? context.desktopIncome
                                            : Colors.transparent,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: _tab == index
                                          ? context.desktopIncome
                                          : context.desktopMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 16),
                    _InvestmentFilterBar(showTradeFilters: _tab != 0),
                    const SizedBox(height: 24),
                    if (_tab == 0)
                      holdings.when(
                        data: (value) {
                          final filter = ref.watch(investmentFilterProvider);
                          final query =
                              filter.ticker?.trim().toLowerCase() ?? '';
                          return InvestmentPortfolioTable(
                            searching:
                                query.isNotEmpty || filter.accountId != null,
                            holdings: value
                                .where(
                                  (h) => h.ticker.toLowerCase().contains(query),
                                )
                                .toList(),
                            accountName: account.asData?.value?.name,
                            pnlRows: realizedPnl.asData?.value ?? const [],
                            onBuy: (holding) => _InvestmentCreateDialog.show(
                              context,
                              initialSide: 'buy',
                              initialTicker: holding.ticker,
                              lockSide: true,
                            ),
                            buildTradeForm: (holding, side, onSaved) =>
                                _HoldingInlineForm(
                                  key: ValueKey('${holding.ticker}-$side'),
                                  holding: holding,
                                  side: side,
                                  onSaved: onSaved,
                                ),
                          );
                        },
                        loading: () => const _InvestmentCard(
                          child: LinearProgressIndicator(minHeight: 3),
                        ),
                        error: (error, _) =>
                            _ErrorCard(message: error.toString()),
                      ),
                    if (_tab == 1)
                      DesktopSection(
                        minWidth: 900,
                        child: rows.when(
                          data: (value) => _InvestmentRowsCard(
                            rows: value,
                            filterActive: ref
                                .watch(investmentFilterProvider)
                                .isActive,
                            yearly: _yearly,
                          ),
                          loading: () => const _InvestmentCard(
                            child: LinearProgressIndicator(minHeight: 3),
                          ),
                          error: (error, _) =>
                              _ErrorCard(message: error.toString()),
                        ),
                      ),
                    if (_tab == 2)
                      DesktopSection(
                        minWidth: 1000,
                        child: realizedPnl.when(
                          data: (value) {
                            final visibleIds =
                                rows.asData?.value.map((r) => r.id).toSet() ??
                                <int>{};
                            return _RealizedPnlCard(
                              rows: value
                                  .where((r) => visibleIds.contains(r.id))
                                  .toList(),
                              yearly: _yearly,
                            );
                          },
                          loading: () => const _InvestmentCard(
                            child: LinearProgressIndicator(minHeight: 3),
                          ),
                          error: (error, _) =>
                              _ErrorCard(message: error.toString()),
                        ),
                      ),
                    if (account.hasError)
                      Text(
                        '투자 계좌를 불러오지 못했습니다.',
                        style: TextStyle(color: context.desktopExpense),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 16,
                    color: context.desktopMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '거래 내역에서 항목을 길게 누르면 여러 건을 선택할 수 있어요.',
                      style: TextStyle(
                        color: context.desktopMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 40),
            ],
          ),
        ),
      ),
    ).bulkSelectionViewport(BulkEntity.investments);
  }
}

class _AddInvestmentButton extends StatelessWidget {
  const _AddInvestmentButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: () => _InvestmentCreateDialog.show(
        context,
        initialSide: 'buy',
        lockSide: true,
      ),
      icon: Icon(Icons.add, size: 18),
      label: Text('투자 거래 추가'),
    );
  }
}

class _InvestmentFilterBar extends ConsumerStatefulWidget {
  const _InvestmentFilterBar({required this.showTradeFilters});
  final bool showTradeFilters;

  @override
  ConsumerState<_InvestmentFilterBar> createState() =>
      _InvestmentFilterBarState();
}

class _InvestmentFilterBarState extends ConsumerState<_InvestmentFilterBar> {
  final _tickerCtrl = TextEditingController();
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _tickerCtrl.text = ref.read(investmentFilterProvider).ticker ?? '';
  }

  @override
  void dispose() {
    _tickerCtrl.dispose();
    super.dispose();
  }

  void _setFilter(InvestmentFilter filter) {
    ref.read(investmentFilterProvider.notifier).state = filter;
  }

  Future<void> _pickDate(bool isFrom) async {
    final filter = ref.read(investmentFilterProvider);
    final initialKey = isFrom ? filter.fromDate : filter.toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialKey == null
          ? DateTime.now()
          : DateTime.parse(initialKey),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    _setFilter(
      filter.copyWith(
        fromDate: isFrom ? toDateKey(picked) : filter.fromDate,
        toDate: isFrom ? filter.toDate : toDateKey(picked),
      ),
    );
  }

  void _reset() {
    _tickerCtrl.clear();
    _setFilter(const InvestmentFilter());
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(investmentFilterProvider);
    final accounts =
        ref.watch(investmentFilterAccountsProvider).asData?.value ?? const [];

    return DesktopSection(
      minWidth: 700,
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 360,
                child: TextField(
                  key: const ValueKey('investment-ticker-filter'),
                  controller: _tickerCtrl,
                  decoration: const InputDecoration(
                    hintText: '종목명·티커 검색',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (value) =>
                      _setFilter(filter.copyWith(ticker: value.trim())),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<int>(
                  key: const ValueKey('investment-account-filter'),
                  initialValue: filter.accountId ?? -1,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    const DropdownMenuItem(value: -1, child: Text('전체 계좌')),
                    for (final account in accounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(account.name),
                      ),
                  ],
                  onChanged: (value) => _setFilter(
                    filter.copyWith(accountId: value == -1 ? null : value),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                key: const ValueKey('desktop-investment-filter-toggle'),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: const Icon(Icons.filter_alt_outlined, size: 18),
                label: Text(_expanded ? '필터 접기' : '필터'),
              ),
            ],
          ),
          if (_expanded) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.showTradeFilters)
                  SegmentedButton<String>(
                    key: const ValueKey('investment-side-filter'),
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('전체')),
                      ButtonSegment(value: 'buy', label: Text('매수')),
                      ButtonSegment(value: 'sell', label: Text('매도')),
                      ButtonSegment(value: 'dividend', label: Text('배당')),
                    ],
                    selected: {filter.side ?? 'all'},
                    emptySelectionAllowed: false,
                    onSelectionChanged: (values) {
                      final side = values.first == 'all' ? null : values.first;
                      _setFilter(filter.copyWith(side: side));
                    },
                  ),
                if (widget.showTradeFilters)
                  OutlinedButton.icon(
                    key: const ValueKey('investment-from-filter'),
                    onPressed: () => _pickDate(true),
                    icon: Icon(Icons.calendar_today, size: 14),
                    label: Text(filter.fromDate ?? '시작일'),
                  ),
                if (widget.showTradeFilters)
                  OutlinedButton.icon(
                    key: const ValueKey('investment-to-filter'),
                    onPressed: () => _pickDate(false),
                    icon: Icon(Icons.calendar_today, size: 14),
                    label: Text(filter.toDate ?? '종료일'),
                  ),
                TextButton.icon(
                  key: const ValueKey('investment-filter-reset'),
                  onPressed: filter.isActive ? _reset : null,
                  icon: Icon(Icons.refresh, size: 16),
                  label: Text('초기화'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InvestmentPeriodNav extends ConsumerWidget {
  const _InvestmentPeriodNav({
    required this.yearly,
    required this.month,
    required this.year,
    required this.onModeChanged,
    required this.onMonthChanged,
    required this.onYearChanged,
  });

  final bool yearly;
  final String month;
  final int year;
  final ValueChanged<bool> onModeChanged;
  final ValueChanged<String> onMonthChanged;
  final ValueChanged<int> onYearChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy =
        ref.watch(statementPeriodProvider).asData?.value ??
        const StatementPeriod();
    final d = parseMonthKey(policy.displayMonth(month));

    void shift(int delta) {
      if (yearly) {
        onYearChanged(year + delta);
      } else {
        onMonthChanged(shiftMonth(month, delta));
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<bool>(
          key: const ValueKey('investment-period-mode'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('월별')),
            ButtonSegment(value: true, label: Text('연별')),
          ],
          selected: {yearly},
          onSelectionChanged: (values) => onModeChanged(values.first),
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: () => shift(-1),
          icon: Icon(Icons.chevron_left),
          tooltip: yearly ? '이전 연도' : '이전 달',
        ),
        OutlinedButton.icon(
          onPressed: () {
            if (yearly) {
              onYearChanged(
                parseMonthKey(
                  policy.displayMonth(ref.read(currentStatementMonthProvider)),
                ).year,
              );
            } else {
              onMonthChanged(ref.read(currentStatementMonthProvider));
            }
          },
          icon: Icon(Icons.calendar_month, size: 18),
          label: Text(yearly ? '$year년' : '${d.year}년 ${d.month}월'),
        ),
        IconButton(
          onPressed: () => shift(1),
          icon: Icon(Icons.chevron_right),
          tooltip: yearly ? '다음 연도' : '다음 달',
        ),
        SizedBox(width: 8),
        const SizedBox(width: 12),
        TextButton(
          onPressed: () {
            onMonthChanged(ref.read(currentStatementMonthProvider));
            onYearChanged(
              parseMonthKey(
                policy.displayMonth(ref.read(currentStatementMonthProvider)),
              ).year,
            );
          },
          child: const Text('오늘'),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, color: context.desktopMuted, size: 22),
            SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.desktopMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _InvestmentCard(
      child: Text(message, style: TextStyle(color: context.desktopExpense)),
    );
  }
}

class _InvestmentCard extends StatelessWidget {
  const _InvestmentCard({required this.child, this.framed = true});

  final Widget child;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    if (!framed) return child;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.desktopBorder),
      ),
      child: Padding(padding: const EdgeInsets.all(24), child: child),
    );
  }
}

String _formatQuantity(double value) {
  return formatInvestmentQuantity(value);
}

String _formatPercent(double value) => '${(value * 100).toStringAsFixed(1)}%';

String _sideLabel(String side) {
  return switch (side) {
    'buy' => '매수',
    'sell' => '매도',
    'dividend' => '배당',
    _ => side,
  };
}

Color _sideColor(BuildContext context, String side) {
  return switch (side) {
    'buy' => context.appExpense,
    'sell' => context.appIncome,
    'dividend' => context.appWarning,
    _ => context.desktopMuted,
  };
}

IconData _sideIcon(String side) {
  return switch (side) {
    'buy' => Icons.south_west,
    'sell' => Icons.north_east,
    'dividend' => Icons.payments_outlined,
    _ => Icons.circle_outlined,
  };
}
