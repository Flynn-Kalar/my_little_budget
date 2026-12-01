import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/providers.dart';
import 'package:my_little_budget/core/date.dart';
import 'package:my_little_budget/features/investments/validation.dart';
import 'package:my_little_budget/ui/mobile/investments/mobile_investments_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_little_budget/ui/shared/investment_quantity_field.dart';
import 'package:my_little_budget/features/investments/quantity_precision.dart';

void main() {
  testWidgets('mobile sell sheet fills and limits quantity from holdings', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await db.close();
      await tester.binding.setSurfaceSize(null);
    });
    await db.investmentsDao.saveInvestment(
      draft: InvestmentDraft(
        side: 'buy',
        occurredOn: currentDateKey(),
        occurredTime: '12:00',
        ticker: 'MAXTEST',
        quantity: 1.2345,
        totalAmount: 1000,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(
          home: Scaffold(body: MobileInvestmentsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAXTEST'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('매도 추가'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('investment-quantity-field'));
    await tester.tap(find.text('최대'));
    expect(tester.widget<TextField>(field).controller!.text, '1.2345');
    await tester.enterText(field, '9999');
    expect(tester.widget<TextField>(field).controller!.text, '1.2345');
    expect(tester.takeException(), isNull);
  });
  test('editing a sale restores only its own ticker quantity', () {
    expect(
      availableSellQuantity(
        ticker: ' A ',
        holdings: {'A': 1.2345},
        originalTicker: 'A',
        originalSellQuantity: 2,
      ),
      3.2345,
    );
    expect(
      availableSellQuantity(
        ticker: 'B',
        holdings: {'B': 1},
        originalTicker: 'A',
        originalSellQuantity: 2,
      ),
      1,
    );
    expect(availableSellQuantity(ticker: 'C', holdings: {}), 0);
  });
  testWidgets('sell maximum, excess input, holding changes and buy input', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    Future<void> show(double? maximum) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InvestmentQuantityField(
              controller: controller,
              maximum: maximum,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final field = find.byType(TextField);
    await show(1.2345);
    await tester.tap(find.text('최대'));
    expect(controller.text, '1.2345');
    await tester.enterText(field, '9999.1234');
    expect(controller.text, '1.2345');
    await tester.enterText(field, '0.5');
    expect(controller.text, '0.5');
    await show(0.25);
    expect(controller.text, '0.2500');
    await show(0);
    expect(controller.text, '0.0000');
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '최대'))
          .onPressed,
      isNull,
    );
    await show(null);
    await tester.enterText(field, '999');
    expect(controller.text, '999');
    expect(find.text('최대'), findsNothing);
  });
}
