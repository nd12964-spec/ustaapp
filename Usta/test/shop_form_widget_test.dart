import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/shop_admin.dart';
import 'package:usta/shop_logic.dart';
import 'package:usta/theme.dart';
import 'package:usta/widgets.dart';

void main() {
  testWidgets('форма магазина: подкатегория выбирается, пустые поля не сохраняются', (tester) async {
    final b = DemoBackend();
    shopRepo = b.shops;
    await tester.runAsync(() => b.auth.verifyCode('+996555123456', '123456'));
    await tester.binding.setSurfaceSize(const Size(500, 3000));
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: const ShopFormScreen(initial: ShopDraft())));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Кирпич и блоки'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Кирпич и блоки'), findsOneWidget);
    final chip =
        tester.widget<PickChip>(find.ancestor(of: find.text('Кирпич и блоки'), matching: find.byType(PickChip)));
    expect(chip.selected, isTrue);
    await tester.tap(find.text('Сохранить'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Напишите название'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Склад');
    await tester.tap(find.text('Сохранить'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Выберите город'), findsOneWidget);
  });
}
