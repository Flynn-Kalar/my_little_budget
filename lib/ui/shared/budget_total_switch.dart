import 'package:flutter/material.dart';

class BudgetTotalSwitch extends StatelessWidget {
  const BudgetTotalSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    value: value,
    onChanged: onChanged,
    contentPadding: EdgeInsets.zero,
    title: const Text('전체 예산에 포함'),
    subtitle: const Text(
      '끄면 홈·예산 합계에서 이 그룹의 예산과 사용액을 제외합니다. '
      '개별 잔액과 초과 알림은 유지됩니다.',
    ),
  );
}
