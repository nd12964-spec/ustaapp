import 'package:flutter_test/flutter_test.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/geo.dart';
import 'package:usta/order_logic.dart';

void main() {
  test('точка в Кыргызстане: та же рамка, что на сервере', () {
    expect(insideKg((lat: 42.87, lng: 74.6)), isTrue);
    expect(insideKg((lat: 55.75, lng: 37.62)), isFalse);
    expect(insideKg((lat: 38.9, lng: 72.0)), isFalse);
  });

  test('демо: автор ставит, двигает и убирает точку; закрытый заказ не трогается', () async {
    final b = DemoBackend();
    await b.auth.verifyCode('+996555123456', '123456');
    final o = await b.orders.save(OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1));

    expect(await b.orders.point(o.id), isNull);
    await b.orders.setPoint(o.id, (lat: 42.8746, lng: 74.6122));
    expect(await b.orders.point(o.id), (lat: 42.8746, lng: 74.6122));
    await b.orders.setPoint(o.id, (lat: 42.85, lng: 74.6));
    expect(await b.orders.point(o.id), (lat: 42.85, lng: 74.6));
    await expectLater(b.orders.setPoint(o.id, (lat: 55.75, lng: 37.62)), throwsA(isA<BackendFailure>()));
    await b.orders.setPoint(o.id, null);
    expect(await b.orders.point(o.id), isNull);

    await b.orders.cancel(o.id);
    await expectLater(b.orders.setPoint(o.id, (lat: 42.85, lng: 74.6)), throwsA(isA<BackendFailure>()));
  });

  test('демо: чужую точку не видно, пока заказчик не выбрал мастера', () async {
    final b = DemoBackend();
    await b.auth.verifyCode('+996555123456', '123456');
    // 9101 — выдуманный заказ другого человека: у него есть точка.
    await expectLater(b.orders.point(9101), throwsA(isA<BackendFailure>()));
    await expectLater(b.orders.setPoint(9101, (lat: 42.85, lng: 74.6)), throwsA(isA<BackendFailure>()));
  });
}
