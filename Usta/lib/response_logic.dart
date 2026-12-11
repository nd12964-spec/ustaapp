// Отклики и выбор исполнителя: проверка отклика, лента мастера, статусы, номера телефонов.
// Чистая логика без экранов, тесты в test/response_logic_test.dart.

import 'l10n.dart';
import 'geo.dart';
import 'models.dart';
import 'order_logic.dart';

const minResponseMessage = 2;
const maxResponseMessage = 1000;

/// Через сколько дней после выбора мастера спросить «Работа выполнена?».
const closeReminderAfter = Duration(days: 3);

/// Отклик в форме, пока мастер его пишет.
class ResponseDraft {
  ResponseDraft({required this.orderId, this.price, this.message = ''});

  factory ResponseDraft.from(OrderResponse r) => ResponseDraft(orderId: r.orderId, price: r.price, message: r.message);

  final int orderId;
  int? price;
  String message;

  Map<String, dynamic> toJson() => {'order_id': orderId, 'price': price, 'message': message.trim()};
}

/// Пустой список — всё в порядке.
List<String> validateResponse(ResponseDraft d) {
  final errors = <String>[];
  final p = d.price;
  if (p == null || p <= 0) {
    errors.add(t('Укажите цену', 'Бааны жазыңыз'));
  } else if (p > maxBudget) {
    errors.add(t('Слишком большая цена', 'Баа өтө чоң'));
  }
  final m = d.message.trim();
  if (m.length < minResponseMessage) {
    errors.add(t('Напишите пару слов заказчику', 'Буйрутмачыга бир-эки сөз жазыңыз'));
  } else if (m.length > maxResponseMessage) {
    errors.add(t('Сообщение длиннее $maxResponseMessage знаков', 'Билдирүү $maxResponseMessage белгиден ашпасын'));
  }
  return errors;
}

/// Заказ в ленте мастера и его отклик, если он уже есть.
typedef FeedItem = ({Order order, OrderResponse? mine});

/// Отбирает ленту: только в моей зоне и/или только срочные. Прямые заказы мне — всегда сверху.
List<FeedItem> filterFeed(List<FeedItem> items, Executor me, {bool myDistricts = false, bool urgentOnly = false}) {
  final result = [
    for (final i in items)
      if ((!myDistricts || i.order.isDirect || Area.of(me).covers(i.order.districtId)) &&
          (!urgentOnly || i.order.isUrgent))
        i,
  ];
  result.sort((a, b) {
    if (a.order.isDirect != b.order.isDirect) return a.order.isDirect ? -1 : 1;
    return b.order.createdAt.compareTo(a.order.createdAt);
  });
  return result;
}

/// Что стало с откликом мастера.
enum ResponseState {
  /// Заказчик ещё выбирает.
  waiting,

  /// Выбрали меня: номер открыт.
  chosen,

  /// Выбрали меня, и заказ закрыт.
  done,

  /// Выбрали другого.
  other,

  /// Заказчик отменил заказ.
  cancelled,
}

ResponseState responseState(Order o, String myId) => switch (o.status) {
      OrderStatus.open => ResponseState.waiting,
      OrderStatus.cancelled => ResponseState.cancelled,
      OrderStatus.assigned => o.selectedExecutorId == myId ? ResponseState.chosen : ResponseState.other,
      OrderStatus.closed => o.selectedExecutorId == myId ? ResponseState.done : ResponseState.other,
    };

Map<ResponseState, String> get responseStateLabels => {
      ResponseState.waiting: t('Заказчик выбирает', 'Буйрутмачы тандап жатат'),
      ResponseState.chosen: t('Вас выбрали', 'Сизди тандашты'),
      ResponseState.done: t('Заказ закрыт', 'Буйрутма жабылды'),
      ResponseState.other: t('Выбрали другого мастера', 'Башка уста тандалды'),
      ResponseState.cancelled: t('Заказ отменён', 'Буйрутма жокко чыгарылды'),
    };

/// Пора спросить заказчика «Работа выполнена?».
bool needsCloseReminder(Order o, DateTime now) {
  final at = o.selectedAt;
  return o.status == OrderStatus.assigned && at != null && now.difference(at) >= closeReminderAfter;
}

/// «1 отклик», «3 отклика», «5 откликов».
String responsesLabel(int n) {
  final n10 = n % 10, n100 = n % 100;
  final word = (n10 == 1 && n100 != 11)
      ? t('отклик', 'сунуш')
      : (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14))
          ? t('отклика', 'сунуш')
          : t('откликов', 'сунуш');
  return '$n $word';
}

/// Номер к виду +996XXXXXXXXX: сервер хранит его без плюса.
String normalizeContactPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  return digits.isEmpty ? '' : '+$digits';
}

/// «+996 555 123 456» для показа. Чужой формат показывается как есть.
String formatPhone(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('996')) {
    return '+996 ${d.substring(3, 6)} ${d.substring(6, 9)} ${d.substring(9)}';
  }
  return phone;
}

/// Ссылка на звонок.
Uri callUri(String phone) => Uri.parse('tel:${normalizeContactPhone(phone)}');

/// Ссылка на чат в WhatsApp: только цифры номера, без плюса.
Uri whatsappUri(String phone, {String text = ''}) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return Uri.https('wa.me', '/$digits', text.isEmpty ? null : {'text': text});
}
