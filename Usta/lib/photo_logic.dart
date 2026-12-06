// Подготовка фото работ перед отправкой: поворот, уменьшение, сжатие в JPEG.
// Место съёмки (GPS), модель телефона и прочие скрытые данные из файла выбрасываются:
// фото видны всем, а сняты они часто в домах заказчиков.

import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Столько же разрешает база (supabase/migrations/20261203000000_work_photos.sql).
const maxPhotos = 10;

/// Хватает на весь экран телефона и с запасом на увеличение, а весит вдвое меньше, чем 1600.
const photoSide = 1280;
const thumbSide = 360;

/// Фото, готовое к отправке: большое и маленькое (для списков, чтобы не тратить интернет).
class PreparedPhoto {
  const PreparedPhoto(this.full, this.thumb);

  final Uint8List full;
  final Uint8List thumb;
}

/// null — файл не открылся как картинка.
PreparedPhoto? preparePhoto(Uint8List source) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(source);
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;
  // Поворот из скрытых данных применяем к самим точкам, потом скрытые данные стираем.
  var image = img.bakeOrientation(decoded);
  image = _fit(image, photoSide);
  // У JPEG нет прозрачности: прозрачный PNG кладём на белый фон, иначе он станет чёрным.
  if (image.hasAlpha) {
    final white = img.Image(width: image.width, height: image.height)..clear(img.ColorRgb8(255, 255, 255));
    image = img.compositeImage(white, image);
  }
  return PreparedPhoto(_jpeg(image, 76), _jpeg(_fit(image, thumbSide), 78));
}

img.Image _fit(img.Image i, int side) {
  if (i.width <= side && i.height <= side) return i;
  return i.width >= i.height
      ? img.copyResize(i, width: side, interpolation: img.Interpolation.average)
      : img.copyResize(i, height: side, interpolation: img.Interpolation.average);
}

Uint8List _jpeg(img.Image i, int quality) {
  final clean = img.Image.from(i)
    ..exif = img.ExifData()
    ..iccProfile = null
    ..textData = null;
  return img.encodeJpg(clean, quality: quality);
}

/// Маленькая копия лежит рядом с большой: `<id>/abc.jpg` → `<id>/abc_s.jpg`.
String thumbPath(String path) => path.replaceFirst(RegExp(r'\.jpg$'), '_s.jpg');
