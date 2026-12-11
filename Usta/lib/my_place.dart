// Мой город: показывается в шапке главной и подставляется в новый заказ.
// Хранится на телефоне. По умолчанию — Бишкек; можно определить по геолокации.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geo.dart';
import 'models.dart';

class MyPlace extends ChangeNotifier {
  MyPlace._();

  static const _prefKey = 'my_place';
  static const bishkek = 1;

  int _id = bishkek;
  bool _chosen = false;

  District get place => placeById(_id) ?? placeById(bishkek)!;

  /// Выбирал ли человек город сам (или по геолокации). Пока нет — показываем Бишкек.
  bool get chosen => _chosen;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getInt(_prefKey);
      if (saved != null && placeById(saved) != null) {
        _id = saved;
        _chosen = true;
      }
    } catch (_) {}
  }

  Future<void> set(int id) async {
    if (placeById(id) == null) return;
    _id = id;
    _chosen = true;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_prefKey, id);
    } catch (_) {}
  }
}

final MyPlace myPlace = MyPlace._();
