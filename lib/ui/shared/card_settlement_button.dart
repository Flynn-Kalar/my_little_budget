import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/daos/accounts_dao.dart';
import '../../data/providers.dart';
import '../../features/accounts/providers.dart';
import '../../features/settings/statement_period.dart';
import '../../features/transactions/providers.dart' show refreshTransactions;

class CardSettlementButton extends ConsumerWidget {
  const CardSettlementButton({super.key, required this.card});

  final AccountBalance card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amount = card.balance < 0 ? -card.balance : 0;
    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.tonalIcon(
        icon: const Icon(Icons.payments_outlined, size: 18),
        label: Text(amount == 0 ? '미납액 없음' : '카드값 정산 · ${formatKRW(amount)}'),
        onPressed: amount == 0 ? null : () => _confirm(context, ref, amount),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref, int amount) async {
    final messenger = ScaffoldMessenger.of(context);
    final bank = ref
        .read(accountBalancesProvider)
        .asData
        ?.value
        .where((a) => a.kind == 'bank' && a.uuid == card.cardPaymentAccountUuid)
        .firstOrNull;
    if (bank == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('카드 편집에서 사용 중인 은행 계좌를 출금계좌로 연결해주세요.')),
      );
      return;
    }
    final after = bank.balance - amount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('카드값 정산'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${bank.name} → ${card.name}'),
            const SizedBox(height: 8),
            Text(
              '오늘까지 미납액 ${formatKRW(amount)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('출금계좌 잔액 ${formatKRW(bank.balance)} → ${formatKRW(after)}'),
            if (after < 0)
              Text(
                '정산 후 계좌 잔액이 마이너스가 됩니다.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            const Text('이전 미납액과 할부 잔여 원금을 포함합니다. 오늘 이후의 지출은 제외합니다.'),
            const SizedBox(height: 8),
            const Text('가계부에 이체로 기록되며 실제 계좌에서 출금되지 않습니다.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('정산하기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    String message;
    try {
      await ref
          .read(accountsDaoProvider)
          .settleCard(
            card: card,
            bank: bank,
            today: ref.read(statementTodayProvider),
          );
      message = '${card.name} 카드값 ${formatKRW(amount)} 정산을 기록했습니다.';
    } on StateError catch (error) {
      message = error.message;
    } catch (_) {
      message = '정산을 기록하지 못했습니다. 다시 시도해주세요.';
    }
    if (!context.mounted) return;
    refreshTransactions(ref);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
