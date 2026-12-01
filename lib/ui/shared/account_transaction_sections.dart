import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/date.dart';
import '../../data/daos/transactions_dao.dart';
import '../../features/settings/statement_period.dart';

class AccountTransactionSections extends ConsumerStatefulWidget {
  const AccountTransactionSections({
    super.key,
    required this.rows,
    required this.builder,
  });
  final List<TransactionRow> rows;
  final Widget Function(List<TransactionRow>) builder;
  @override
  ConsumerState<AccountTransactionSections> createState() =>
      _AccountTransactionSectionsState();
}

class _AccountTransactionSectionsState
    extends ConsumerState<AccountTransactionSections> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final today = toDateKey(ref.watch(statementTodayProvider));
    final planned = widget.rows
        .where((r) => r.occurredOn.compareTo(today) > 0)
        .toList();
    final completed = widget.rows
        .where((r) => r.occurredOn.compareTo(today) <= 0)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (planned.isNotEmpty) ...[
          ListTile(
            key: const ValueKey('account-planned-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text('예정 거래 (${planned.length}건)'),
            trailing: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => _expanded = !_expanded),
          ),
          if (_expanded) widget.builder(planned),
        ],
        if (completed.isNotEmpty) widget.builder(completed),
      ],
    );
  }
}
