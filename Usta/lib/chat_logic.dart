// Чат: проверка сообщения, подписи времени и группировка по дням. Тесты в test/chat_logic_test.dart.

import 'l10n.dart';
import 'models.dart';

const maxMessageText = 2000;

/// Пустой список — можно отправлять. Пустой текст допустим, если есть фото.
List<String> validateMessage(String text, {bool hasPhoto = false}) {
  final s = text.trim();
  return [
    if (s.isEmpty && !hasPhoto) t('Напишите сообщение', 'Билдирүү жазыңыз'),
    if (s.length > maxMessageText)
      t('Сообщение длиннее $maxMessageText знаков', 'Билдирүү $maxMessageText белгиден ашпасын'),
  ];
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Время под сообщением: «14:05».
String formatClock(DateTime at) {
  final a = at.toLocal();
  return '${_two(a.hour)}:${_two(a.minute)}';
}

List<String> get _months => [
      t('января', 'январь'),
      t('февраля', 'февраль'),
      t('марта', 'март'),
      t('апреля', 'апрель'),
      t('мая', 'май'),
      t('июня', 'июнь'),
      t('июля', 'июль'),
      t('августа', 'август'),
      t('сентября', 'сентябрь'),
      t('октября', 'октябрь'),
      t('ноября', 'ноябрь'),
      t('декабря', 'декабрь')
    ];

/// Заголовок дня в переписке: «Сегодня», «Вчера», «5 декабря».
String formatDay(DateTime at, DateTime now) {
  final a = at.toLocal(), n = now.toLocal();
  final day = DateTime(a.year, a.month, a.day);
  final today = DateTime(n.year, n.month, n.day);
  if (day == today) return t('Сегодня', 'Бүгүн');
  if (day == today.subtract(const Duration(days: 1))) return t('Вчера', 'Кечээ');
  final s = isKy ? '${a.day}-${_months[a.month - 1]}' : '${a.day} ${_months[a.month - 1]}';
  if (a.year == n.year) return s;
  return t('$s ${a.year}', '${a.year}-ж. $s');
}

/// Нужен ли заголовок дня перед сообщением [i]: первое или другой день, чем у предыдущего.
bool startsNewDay(List<ChatMessage> list, int i) {
  if (i == 0) return true;
  final a = list[i - 1].createdAt.toLocal(), b = list[i].createdAt.toLocal();
  return a.year != b.year || a.month != b.month || a.day != b.day;
}

/// Подпись последнего сообщения в списке чатов.
String lastLine(ChatSummary c, String myId) {
  final m = c.last;
  if (m == null) return t('Сообщений пока нет. Напишите первым', 'Билдирүү жок. Биринчи жазыңыз');
  final body = m.text.trim().isEmpty ? t('Фото', 'Сүрөт') : m.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return m.senderId == myId ? t('Вы: $body', 'Сиз: $body') : body;
}

/// Сколько чатов с непрочитанными: для значка на вкладке.
int unreadChats(List<ChatSummary> chats) => chats.where((c) => c.unread > 0).length;
