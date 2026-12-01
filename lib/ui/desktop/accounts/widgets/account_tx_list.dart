import '../../../shared/account_transaction_sections.dart';
import '../../../shared/category_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/date.dart';
import '../../../../core/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/daos/transactions_dao.dart';
import '../../../../features/investments/quantity_precision.dart';
import '../../../../core/color_hex.dart';
import '../../transactions/widgets/transaction_edit_dialog.dart';
import 'package:my_little_budget/features/accounts/providers.dart';
import 'adjustment_edit_dialog.dart';
import '../../../shared/account_transaction_month_header.dart';
import '../../../shared/account_transaction_balance.dart';

const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

String _dateHeader(String dateKey) {
  final yy = dateKey.substring(2, 4);
  final mm = dateKey.substring(5, 7);
  final dd = dateKey.substring(8, 10);
  final dt = DateTime.parse('${dateKey}T00:00:00');
  return '$yy.$mm.$dd (${_weekdays[dt.weekday % 7]})';
}

/// SPEC §4.3 — 자산 상세 거래 목록.
class AccountTxList extends ConsumerWidget {
  const AccountTxList({
    super.key,
    required this.accountId,
    required this.initialBalance,
  });

  final int accountId;
  final int initialBalance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(accountTransactionsProvider(accountId));
    final filter = ref.watch(accountDetailFilterProvider(accountId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AccountDetailFilterBar(accountId: accountId),
        SizedBox(height: 12),
        async.when(
          loading: () => Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(40),
            child: Center(child: Text('불러오기 오류: $e')),
          ),
          data: (rows) {
            if (rows.isEmpty) {
              return Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: context.desktopBorder),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      filter.isActive ? '필터 결과가 없습니다.' : '거래 내역이 없습니다.',
                      style: TextStyle(color: context.desktopMuted),
                    ),
                  ),
                  SizedBox(height: 20),
                  _InitialBalanceRow(initialBalance: initialBalance),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AccountTransactionSections(
                  key: ValueKey(accountId),
                  rows: rows,
                  builder: (rows) {
                    // Keep the existing descending row order within month/day groups.
                    final months =
                        <String, Map<String, List<TransactionRow>>>{};
                    for (final r in rows) {
                      final days = months[r.occurredOn.substring(0, 7)] ??= {};
                      (days[r.occurredOn] ??= []).add(r);
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final month in months.entries) ...[
                          AccountTransactionMonthHeader(
                            key: ValueKey('desktop-account-month-${month.key}'),
                            monthKey: month.key,
                          ),
                          for (final entry in month.value.entries) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 16,
                                bottom: 6,
                              ),
                              child: Text(
                                _dateHeader(entry.key),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.desktopMuted,
                                ),
                              ),
                            ),
                            for (final row in entry.value)
                              _TxRowItem(row: row, accountId: accountId),
                          ],
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                _InitialBalanceRow(initialBalance: initialBalance),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AccountDetailFilterBar extends ConsumerWidget {
  const _AccountDetailFilterBar({required this.accountId});

  final int accountId;

  Future<void> _pickDate(
    BuildContext context,
    WidgetRef ref,
    AccountDetailFilter filter,
    bool isFrom,
  ) async {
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
    ref.read(accountDetailFilterProvider(accountId).notifier).state = filter
        .copyWith(
          fromDate: isFrom ? toDateKey(picked) : filter.fromDate,
          toDate: isFrom ? filter.toDate : toDateKey(picked),
        );
  }

  void _toggleCategory(
    WidgetRef ref,
    AccountDetailFilter filter,
    int categoryId,
    bool selected,
  ) {
    final next = {...filter.categoryIds};
    selected ? next.add(categoryId) : next.remove(categoryId);
    ref.read(accountDetailFilterProvider(accountId).notifier).state = filter
        .copyWith(categoryIds: next);
  }

  void _toggleTag(
    WidgetRef ref,
    AccountDetailFilter filter,
    int tagId,
    bool selected,
  ) {
    final next = {...filter.tagIds};
    selected ? next.add(tagId) : next.remove(tagId);
    ref.read(accountDetailFilterProvider(accountId).notifier).state = filter
        .copyWith(tagIds: next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(accountDetailFilterProvider(accountId));
    final categories =
        ref.watch(accountDetailCategoriesProvider).asData?.value ?? const [];
    final tags = ref.watch(accountDetailTagsProvider).asData?.value ?? const [];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.desktopSurface,
        border: Border.all(color: context.desktopBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('account-detail-from-filter'),
                onPressed: () => _pickDate(context, ref, filter, true),
                icon: Icon(Icons.calendar_today, size: 14),
                label: Text(filter.fromDate ?? '시작일'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('account-detail-to-filter'),
                onPressed: () => _pickDate(context, ref, filter, false),
                icon: Icon(Icons.calendar_today, size: 14),
                label: Text(filter.toDate ?? '종료일'),
              ),
              TextButton.icon(
                key: const ValueKey('account-detail-filter-reset'),
                onPressed: filter.isActive
                    ? () {
                        ref
                                .read(
                                  accountDetailFilterProvider(
                                    accountId,
                                  ).notifier,
                                )
                                .state =
                            const AccountDetailFilter();
                      }
                    : null,
                icon: Icon(Icons.refresh, size: 16),
                label: Text('초기화'),
              ),
            ],
          ),
          if (categories.isNotEmpty) ...[
            SizedBox(height: 10),
            Text(
              '카테고리',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.desktopMuted,
              ),
            ),
            SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final category in categories)
                  FilterChip(
                    key: ValueKey('account-category-filter-${category.id}'),
                    label: Text(category.name),
                    selected: filter.categoryIds.contains(category.id),
                    onSelected: (selected) =>
                        _toggleCategory(ref, filter, category.id, selected),
                  ),
              ],
            ),
          ],
          if (tags.isNotEmpty) ...[
            SizedBox(height: 10),
            Text(
              '태그',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.desktopMuted,
              ),
            ),
            SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in tags)
                  FilterChip(
                    key: ValueKey('account-tag-filter-${tag.id}'),
                    label: Text('#${tag.name}'),
                    selected: filter.tagIds.contains(tag.id),
                    onSelected: (selected) =>
                        _toggleTag(ref, filter, tag.id, selected),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TxRowItem extends ConsumerWidget {
  const _TxRowItem({required this.row, required this.accountId});
  final TransactionRow row;
  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (row.source == 'investment') {
      return _InvestmentVirtualRow(row: row);
    }
    if (row.type == 'adjustment') {
      return _AdjustmentRow(row: row, accountId: accountId);
    }
    return _GeneralRow(row: row, accountId: accountId);
  }
}

class _GeneralRow extends ConsumerWidget {
  const _GeneralRow({required this.row, required this.accountId});
  final TransactionRow row;
  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTransfer = row.type == 'transfer';
    final isIncome = row.type == 'income';
    final showTime = row.occurredTime != '00:00';

    final Widget leading;
    final String title;
    final List<String> metaParts;
    final Color amountColor;
    final String sign;

    if (isTransfer) {
      final isIncoming = row.toAccountId == accountId;
      final counterpart = isIncoming ? row.fromAccountName : row.toAccountName;
      final direction = isIncoming ? '← 이체 입금' : '→ 이체 출금';
      leading = CircleAvatar(
        radius: 14,
        backgroundColor: context.desktopSelectedSurface,
        child: Icon(Icons.swap_horiz, size: 16, color: context.desktopMuted),
      );
      title = direction;
      metaParts = [
        if (showTime) row.occurredTime,
        ?counterpart,
        if (row.memo != null) row.memo!,
      ];
      amountColor = isIncoming ? context.desktopIncome : context.desktopExpense;
      sign = isIncoming ? '+' : '-';
    } else {
      leading = CategoryIconBadge(
        name: row.categoryName,
        iconId: row.categoryIcon,
        colorHex: row.categoryColor,
        type: row.type,
        size: 32,
      );
      title = row.categoryName ?? '(카테고리 없음)';
      metaParts = [
        if (showTime) row.occurredTime,
        if (row.installmentMonths != null) '${row.installmentMonths}개월 할부',
        if (row.memo != null) row.memo!,
      ];
      amountColor = isIncome ? context.desktopIncome : context.desktopExpense;
      sign = isIncome ? '+' : '-';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: context.desktopSurface,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () async {
            await TransactionEditDialog.show(context, row);
            refreshAccountDetail(ref, accountId);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: context.desktopBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                SizedBox(width: 32, child: Center(child: leading)),
                SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (row.tags.isNotEmpty) ...[
                            SizedBox(width: 8),
                            for (final t in row.tags)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: _TagChip(name: t.name, color: t.color),
                              ),
                          ],
                        ],
                      ),
                      if (metaParts.isNotEmpty)
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.desktopMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$sign${formatKRW(row.amount)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: amountColor,
                      ),
                    ),
                    if (row.balanceAfter != null)
                      AccountTransactionBalance(row: row),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdjustmentRow extends ConsumerWidget {
  const _AdjustmentRow({required this.row, required this.accountId});
  final TransactionRow row;
  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delta = row.amount;
    final isUp = delta > 0;
    final color = isUp ? context.desktopIncome : context.desktopExpense;
    final sign = isUp ? '+' : '−';
    final showTime = row.occurredTime != '00:00';
    final metaParts = [
      if (showTime) row.occurredTime,
      if (row.memo != null) row.memo!,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: context.desktopSurface,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => AdjustmentEditDialog.show(
            context,
            row: row,
            accountId: accountId,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(
                color: context.desktopBorder,
                style: BorderStyle.solid,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: context.desktopSelectedSurface,
                  child: Icon(
                    Icons.tune,
                    size: 14,
                    color: context.desktopMuted,
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '잔액 조정',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (metaParts.isNotEmpty)
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.desktopMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$sign${formatKRW(delta.abs())}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                    if (row.balanceAfter != null)
                      AccountTransactionBalance(row: row),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InvestmentVirtualRow extends StatelessWidget {
  const _InvestmentVirtualRow({required this.row});
  final TransactionRow row;

  @override
  Widget build(BuildContext context) {
    final side = row.investmentSide ?? '';
    final impact = row.balanceImpact ?? 0;
    final sideLabel =
        {'buy': '매수', 'sell': '매도', 'dividend': '배당'}[side] ?? side;
    final sideColor = switch (side) {
      'buy' => context.desktopMuted,
      'sell' => context.desktopIncome,
      _ => context.desktopTransfer, // dividend
    };
    final amountColor = impact > 0
        ? context.desktopIncome
        : impact < 0
        ? context.desktopExpense
        : context.desktopMuted;
    final sign = impact > 0
        ? '+'
        : impact < 0
        ? '−'
        : '';
    final amountText = side == 'buy'
        ? '자산 전환'
        : '$sign${formatKRW(impact.abs())}';
    final detail = switch (side) {
      'buy' =>
        '매입 ${formatKRW(row.originalAmount ?? 0)} · '
            '${_qty(row.quantity)}주',
      'sell' =>
        '매도 ${formatKRW(row.originalAmount ?? 0)} · '
            '평단원가 ${formatKRW(row.costBasis ?? 0)}',
      _ => '배당금',
    };
    final showTime = row.occurredTime != '00:00';
    final meta = [if (showTime) row.occurredTime, detail].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: context.desktopSurface,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => context.go('/investments'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: context.desktopBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: sideColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    sideLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: sideColor,
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.ticker ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.desktopMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amountText,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: amountColor,
                      ),
                    ),
                    if (row.balanceAfter != null)
                      AccountTransactionBalance(row: row),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _qty(double? q) {
    if (q == null) return formatInvestmentQuantity(0);
    // 소수점 12자리까지, 불필요한 0 제거
    return formatInvestmentQuantity(q);
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.name, required this.color});
  final String name;
  final String color;

  @override
  Widget build(BuildContext context) {
    final c = colorFromHex(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text('#$name', style: TextStyle(fontSize: 10, color: c)),
    );
  }
}

class _InitialBalanceRow extends StatelessWidget {
  const _InitialBalanceRow({required this.initialBalance});
  final int initialBalance;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text(
            '초기',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.desktopMuted,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: context.desktopSurface,
            border: Border.all(color: context.desktopBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.desktopMuted,
                ),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  '초기 잔액',
                  style: TextStyle(fontSize: 14, color: context.desktopMuted),
                ),
              ),
              Text(
                formatKRW(initialBalance),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.desktopMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
