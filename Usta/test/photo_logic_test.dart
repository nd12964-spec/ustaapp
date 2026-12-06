import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:usta/photo_logic.dart';

void main() {
  img.Image photo(int w, int h) => img.Image(width: w, height: h)..clear(img.ColorRgb8(200, 120, 40));

  test('большое фото уменьшается с сохранением пропорций', () {
    final p = preparePhoto(img.encodeJpg(photo(4000, 3000)))!;
    final full = img.decodeJpg(p.full)!;
    expect((full.width, full.height), (1280, 960));
    final thumb = img.decodeJpg(p.thumb)!;
    expect((thumb.width, thumb.height), (360, 270));
  });

  test('маленькое фото не растягивается', () {
    final full = img.decodeJpg(preparePhoto(img.encodeJpg(photo(300, 200)))!.full)!;
    expect((full.width, full.height), (300, 200));
  });

  test('скрытые данные стираются, поворот применяется', () {
    final src = photo(800, 400);
    src.exif.imageIfd.orientation = 6; // телефон держали вертикально
    src.exif.imageIfd['Model'] = img.IfdValueAscii('SecretPhone');
    src.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
    final bytes = img.encodeJpg(src);
    expect(latin1.decode(bytes), contains('SecretPhone'));

    final p = preparePhoto(bytes)!;
    for (final out in [p.full, p.thumb]) {
      expect(latin1.decode(out), isNot(contains('SecretPhone')));
      expect(latin1.decode(out), isNot(contains('Exif')));
    }
    final full = img.decodeJpg(p.full)!;
    expect((full.width, full.height), (400, 800));
  });

  test('прозрачный PNG получает белый фон', () {
    final png = img.encodePng(img.Image(width: 50, height: 50, numChannels: 4));
    final c = img.decodeJpg(preparePhoto(png)!.full)!.getPixel(25, 25);
    expect(c.r, greaterThan(250));
  });

  test('не картинка — null, а не падение', () {
    expect(preparePhoto(Uint8List.fromList(utf8.encode('это не фото'))), isNull);
    expect(preparePhoto(Uint8List(0)), isNull);
  });

  test('путь маленькой копии', () {
    expect(thumbPath('u1/abc.jpg'), 'u1/abc_s.jpg');
  });
}
