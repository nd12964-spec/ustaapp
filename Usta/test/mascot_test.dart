import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/mascot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  void finish() => mascot.clipFinished(mascot.play);

  test('выглянул → реакция → ожидание; один раз по ключу; нажатие прячет', () async {
    await mascot.setEnabled(true);
    expect(mascot.visible, isFalse);

    mascot.react(MascotClip.wave, key: 'hello');
    expect(mascot.clip, MascotClip.peekIn);
    finish();
    expect(mascot.clip, MascotClip.wave);
    finish();
    expect(mascot.clip, MascotClip.idle);

    // Та же подсказка второй раз за запуск не показывается.
    mascot.react(MascotClip.point, key: 'hello');
    expect(mascot.clip, MascotClip.idle);

    // Из ожидания реакция начинается сразу, без повторного «выглядывания».
    mascot.react(MascotClip.happy);
    expect(mascot.clip, MascotClip.happy);
    finish();
    expect(mascot.clip, MascotClip.idle);

    mascot.dismiss();
    expect(mascot.clip, MascotClip.hide);
    finish();
    expect(mascot.visible, isFalse);
  });

  test('работа до готово; выключенный маскот молчит', () async {
    await mascot.setEnabled(true);
    mascot.working();
    expect(mascot.clip, MascotClip.peekIn);
    finish();
    expect(mascot.clip, MascotClip.work);
    mascot.done();
    expect(mascot.clip, MascotClip.happy);

    await mascot.setEnabled(false);
    expect(mascot.visible, isFalse);
    mascot.react(MascotClip.wave);
    expect(mascot.visible, isFalse);
    expect((await SharedPreferences.getInstance()).getBool('mascot_enabled'), isFalse);
  });

  test('после «показать» смотрит на кнопку; снизу — только когда спрятан', () async {
    await mascot.setEnabled(true);
    mascot.react(MascotClip.point);
    expect(mascot.clip, MascotClip.peekIn);
    finish();
    expect(mascot.clip, MascotClip.point);
    finish();
    expect(mascot.clip, MascotClip.lookLeft);

    // Справа виден — снизу не перебивает.
    mascot.peekFromBottom();
    expect(mascot.side, MascotSide.right);

    mascot.dismiss();
    finish();
    expect(mascot.visible, isFalse);

    mascot.peekFromBottom(key: 'notice-1');
    expect(mascot.clip, MascotClip.peekInBottom);
    expect(mascot.side, MascotSide.bottom);
    finish();
    expect(mascot.clip, MascotClip.idleBottom);
    mascot.dismiss();
    expect(mascot.clip, MascotClip.hideBottom);
    finish();
    expect(mascot.visible, isFalse);
    mascot.peekFromBottom(key: 'notice-1');
    expect(mascot.visible, isFalse); // тот же повод второй раз не показываем

    // Реакция, пока он снизу: снизу убирается, справа выглядывает.
    mascot.peekFromBottom();
    mascot.react(MascotClip.happy);
    expect(mascot.clip, MascotClip.peekIn);
    expect(mascot.side, MascotSide.right);
  });

  test('после позы взгляда сам прячется по таймеру', () async {
    await mascot.setEnabled(true);
    mascot.dismiss();
    if (mascot.visible) finish();
    mascot.react(MascotClip.point, stay: const Duration(milliseconds: 30));
    finish(); // peekIn
    finish(); // point
    expect(mascot.clip, MascotClip.lookLeft);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(mascot.clip, MascotClip.hide);
  });
}
