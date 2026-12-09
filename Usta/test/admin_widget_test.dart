import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/admin_screens.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';

void main() {
  testWidgets('«Блок» в разделе «Люди» спрашивает подтверждение и блокирует', (tester) async {
    final b = DemoBackend();
    auth = b.auth;
    adminRepo = b.admin;
    catalogRepo = b.catalog;
    await tester.runAsync(() => b.auth.verifyCode('+996555123456', '123456'));
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(const MaterialApp(home: AdminScreen()));
    await tester.pump();
    await tester.tap(find.text('Люди').first);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Нурлан Б.'), findsOneWidget);
    await tester.tap(find.text('Блок').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Заблокировать Нурлан Б.?'), findsOneWidget);
    await tester.tap(find.text('Заблокировать'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Заблокирован'), findsWidgets);
    expect(find.text('Разблокировать'), findsOneWidget); // кнопка сменилась
  });
}
