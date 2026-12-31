import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_little_budget/data/daos/transaction_presets_dao.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/providers.dart';
import 'package:my_little_budget/ui/desktop/settings/transaction_presets_screen.dart';
import 'package:my_little_budget/ui/desktop/transactions/widgets/transaction_preset_picker_dialog.dart';
import 'package:my_little_budget/ui/mobile/settings/mobile_transaction_presets_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Presets extends Fake implements TransactionPresetsDao {
  @override
  Future<List<TransactionPresetListItem>> listPresets() async => [
    for (final id in [1, 2])
      TransactionPresetListItem(
        preset: TransactionPreset(
          id: id,
          uuid: 'uuid-$id',
          name: 'Preset $id',
          type: 'expense',
          amount: 100,
          createdAt: '',
          updatedAt: '',
          syncStatus: 'pending',
        ),
        tagNames: const [],
      ),
  ];
}

void main() {
  testWidgets('dragging presets only changes picker order after saving', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    Future<void> open(Widget screen) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            transactionPresetsDaoProvider.overrideWithValue(_Presets()),
          ],
          child: MaterialApp(home: screen),
        ),
      );
      await tester.pumpAndSettle();
    }

    double top(int id) => tester.getTopLeft(find.text('Preset $id')).dy;
    for (final action in ['취소', '저장']) {
      await open(
        action == '취소'
            ? const TransactionPresetsScreen()
            : const MobileTransactionPresetsScreen(),
      );
      expect(top(1), lessThan(top(2)));
      await tester.tap(find.text('순서 변경'));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).first),
      );
      await tester.pump();
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      for (int i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      final dialog = find.byType(ReorderableListView);
      double draftTop(int id) => tester
          .getTopLeft(
            find.descendant(of: dialog, matching: find.text('Preset $id')),
          )
          .dy;
      expect(draftTop(1), greaterThan(draftTop(2)));
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(top(1) > top(2), action == '저장');
    }
    await (await SharedPreferences.getInstance()).reload();
    await open(const TransactionPresetPickerDialog());
    expect(top(1), greaterThan(top(2)));
  });
}
