import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/photo_logic.dart';
import 'package:usta/profile_logic.dart';

ExecutorDraft _valid() => ExecutorDraft(categoryIds: {1}, area: const Area(cities: {1}));

void main() {
  group('normalizeKgPhone', () {
    test('понимает разные записи одного номера', () {
      for (final input in [
        '555123456',
        '0555 12 34 56',
        '+996 555 123 456',
        '996555123456',
        '+996 (555) 12-34-56',
      ]) {
        expect(normalizeKgPhone(input), '+996555123456', reason: input);
      }
    });

    test('отклоняет чужие и неполные номера', () {
      for (final input in [
        '',
        '12345',
        '55512345',
        '5551234567',
        '+7 701 123 45 67',
        '012345678',
        '+996 055 123 456'
      ]) {
        expect(normalizeKgPhone(input), isNull, reason: input);
      }
    });

    test('formatKgPhone', () {
      expect(formatKgPhone('+996555123456'), '+996 555 123 456');
      expect(formatKgPhone('996700000111'), '+996 700 000 111');
      expect(formatKgPhone('abc'), 'abc');
    });
  });

  test('validatePersonName', () {
    expect(validatePersonName('Азамат', field: 'имя'), isNull);
    expect(validatePersonName('  ', field: 'имя'), 'Укажите имя');
    expect(validatePersonName('', field: 'фамилию', required: false), isNull);
    expect(validatePersonName('123', field: 'имя'), 'Нужны буквы');
    expect(validatePersonName('А' * 61, field: 'имя'), 'Слишком длинно');
  });

  group('validateExecutorDraft', () {
    test('минимальная анкета: специальность и где работает', () {
      expect(validateExecutorDraft(_valid()), isEmpty);
      expect(validateExecutorDraft(ExecutorDraft()), [
        'Выберите хотя бы одну специальность',
        'Выберите, где вы работаете',
      ]);
    });

    test('бригада требует размер от 2 до 100', () {
      final d = _valid()..kind = ExecutorKind.brigade;
      expect(validateExecutorDraft(d), hasLength(1));
      d.brigadeSize = 1;
      expect(validateExecutorDraft(d), hasLength(1));
      d.brigadeSize = 5;
      expect(validateExecutorDraft(d), isEmpty);
    });

    test('цены: название, сумма больше нуля, не больше 10', () {
      final d = _valid()..prices = [const PriceFrom('', 500)];
      expect(validateExecutorDraft(d), ['У каждой цены должно быть название работы']);
      d.prices = [const PriceFrom('Плитка', 0)];
      expect(validateExecutorDraft(d), ['Цена должна быть больше нуля']);
      d.prices = List.filled(11, const PriceFrom('Плитка', 700, 'м²'));
      expect(validateExecutorDraft(d), ['Не больше 10 цен']);
    });

    test('опыт и длина рассказа', () {
      final d = _valid()
        ..experienceYears = 71
        ..about = 'а' * 1001;
      expect(validateExecutorDraft(d), hasLength(2));
    });

    test('toJson отдаёт то, что ждёт save_my_executor', () {
      final d = ExecutorDraft(
        kind: ExecutorKind.master,
        brigadeSize: 4, // у мастера размер бригады не отправляется
        categoryIds: {12, 1},
        area: const Area(regions: {3}, cities: {16, 1}),
        prices: [const PriceFrom(' Плитка ', 700, 'м²')],
      );
      expect(d.toJson(), {
        'kind': 'master',
        'brigade_size': null,
        'category_ids': [1, 12],
        'covers_country': false,
        'region_ids': [3],
        'district_ids': [1], // Токмок (16) уже входит в Чуйскую область
        'experience_years': null,
        'about': '',
        'prices': [
          {'title': 'Плитка', 'amount_som': 700, 'unit': 'м²'},
        ],
        'is_active': true,
      });
    });
  });

  group('демо-сервер', () {
    test('вход, имя, анкета появляется в каталоге и исчезает после удаления аккаунта', () async {
      final b = DemoBackend();
      await expectLater(b.auth.verifyCode('+996555123456', '000000'), throwsA(isA<BackendFailure>()));
      await b.auth.verifyCode('+996555123456', '123456');
      expect(b.auth.account?.isComplete, isFalse);
      await b.auth.saveName(firstName: 'Азамат', lastName: 'Токтогулов', giveConsent: true);
      expect(b.auth.account?.isComplete, isTrue);

      final before = (await b.catalog.executors()).length;
      await b.executors.saveMine(_valid());
      final list = await b.catalog.executors();
      expect(list.length, before + 1);
      expect(list.last.displayName, 'Азамат Т.');

      await b.executors.setActive(false);
      expect((await b.executors.mine())?.isActive, isFalse);

      await b.auth.deleteAccount();
      expect(b.auth.account, isNull);
      expect((await b.catalog.executors()).length, before);
    });

    test('фото: не больше 10, переживают правку анкеты, исчезают с аккаунтом', () async {
      final b = DemoBackend();
      final photo = PreparedPhoto(Uint8List(1), Uint8List(1));
      await b.auth.verifyCode('+996555123456', '123456');
      await b.auth.saveName(firstName: 'Азамат', lastName: '', giveConsent: true);
      await expectLater(b.executors.addPhoto(photo), throwsA(isA<BackendFailure>()));

      await b.executors.saveMine(_valid());
      for (var i = 0; i < maxPhotos; i++) {
        await b.executors.addPhoto(photo);
      }
      await expectLater(b.executors.addPhoto(photo), throwsA(isA<BackendFailure>()));
      await b.executors.removePhoto((await b.executors.mine())!.photos.first);
      await b.executors.saveMine(_valid());
      expect((await b.executors.mine())!.photos.length, maxPhotos - 1);

      await b.auth.deleteAccount();
      await b.auth.verifyCode('+996555123456', '123456');
      await b.executors.saveMine(_valid());
      expect((await b.executors.mine())!.photos, isEmpty);
    });

    test('анкету без входа сохранить нельзя', () async {
      final b = DemoBackend();
      await expectLater(b.executors.saveMine(_valid()), throwsA(isA<BackendFailure>()));
    });
  });
}
