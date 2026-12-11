// Админка: сводка, жалобы, люди, заказы, категории, магазины. Видна только администратору (профиль → «Админка»).
// Сервер сам проверяет права в каждой функции, экран — только удобство.

import 'package:flutter/material.dart';

import 'admin_logic.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'order_logic.dart';
import 'response_logic.dart';
import 'review_screens.dart';
import 'shop_admin.dart';
import 'theme.dart';
import 'widgets.dart';

void openAdmin(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminScreen()));

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;

  static List<String> get _tabs => [
        t('Сводка', 'Жыйынтык'),
        t('Жалобы', 'Даттануулар'),
        t('Люди', 'Колдонуучулар'),
        t('Заказы', 'Буйрутмалар'),
        t('Категории', 'Категориялар'),
        t('Магазины', 'Дүкөндөр')
      ];

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: t('Админка', 'Админ панель'),
      child: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PickChip(label: _tabs[i], selected: _tab == i, onTap: () => setState(() => _tab = i)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => const _Stats(),
              1 => const _Reports(),
              2 => const _Users(),
              3 => const _Orders(),
              4 => const _Categories(),
              _ => const ShopsAdminTab(),
            },
          ),
        ],
      ),
    );
  }
}

/// Загрузка с ошибкой и «потяните, чтобы обновить» — общая основа разделов.
class _Loader<T> extends StatefulWidget {
  const _Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() {
        _future = widget.load();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snap.error is BackendFailure ? '${snap.error}' : t('Не загрузилось', 'Жүктөлгөн жок'),
                      style: ts(15, color: C.muted), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  SecondaryButton(label: t('Повторить', 'Кайталоо'), onTap: _reload),
                ],
              ),
            ),
          );
        }
        final data = snap.data;
        if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
        return RefreshIndicator(
          color: C.ink,
          onRefresh: () async {
            _reload();
            await _future;
          },
          child: widget.builder(context, data, _reload),
        );
      },
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String text, String yes, {bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.white,
      title: Text(title, style: ts(20, w: 700)),
      content: Text(text, style: ts(15, h: 1.4)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Отмена', 'Жокко чыгаруу'), style: ts(15, w: 600))),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes, style: ts(15, w: 600, color: danger ? C.red : C.ink)),
        ),
      ],
    ),
  );
  return r == true;
}

Future<void> _run(BuildContext context, Future<void> Function() action, String done, VoidCallback reload) async {
  try {
    await action();
    if (context.mounted) showSoon(context, done);
  } on BackendFailure catch (e) {
    if (context.mounted) showSoon(context, e.message);
  }
  reload();
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.bg, this.fg});

  final String text;
  final Color? bg;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 6, top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: smoothDecoration(radius: 999, color: bg ?? C.inkTint),
      child: Text(text, style: ts(12, w: 600, color: fg ?? C.ink)),
    );
  }
}

Decoration get _card => smoothDecoration(radius: 18, color: C.glass, border: glassBorder);

// ───────────── Сводка ─────────────

class _Stats extends StatelessWidget {
  const _Stats();

  @override
  Widget build(BuildContext context) {
    return _Loader<Map<String, int>>(
      load: adminRepo.stats,
      builder: (context, s, _) {
        int v(String k) => s[k] ?? 0;
        String perWeek(String k) => t('+${v(k)} за неделю', '+${v(k)} жумада');
        final answered = v('answered_24h'), weekOld = v('orders_week_old');
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: smoothDecoration(radius: cardRadius, color: C.ink),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('Закрыто заказов за 7 дней', '7 күндө жабылган буйрутмалар'),
                      style: ts(14, color: C.onInk.withValues(alpha: 0.75))),
                  const SizedBox(height: 4),
                  Text('${v('closed_week')}', style: ts(40, w: 700, color: C.onInk, ls: -1)),
                  const SizedBox(height: 4),
                  Text(
                      t('Главная цифра по ТЗ: сходится ли петля «заказ → отклик → выбор → работа».',
                          'ТТ боюнча негизги көрсөткүч: «буйрутма → сунуш → тандоо → иш» цикли иштейби.'),
                      style: ts(12.5, h: 1.35, color: C.onInk.withValues(alpha: 0.75))),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _Big(
              title: t('Заказы с откликом за сутки', 'Сутка ичинде сунуш алган буйрутмалар'),
              value: percent(v('answered_24h'), v('orders_week_old')),
              note: t(
                '$answered из $weekOld заказов недели (не считая последних суток)',
                'Жуманын $weekOld буйрутмасынын $answered (акыркы суткасыз)',
              ),
            ),
            const SizedBox(height: 18),
            _Section(t('Люди', 'Колдонуучулар'), [
              (t('Пользователей', 'Колдонуучулар'), '${v('users')}', perWeek('users_week')),
              (t('Мастеров в каталоге', 'Каталогдогу усталар'), '${v('executors')}', null),
              (t('Заблокировано', 'Бөгөттөлгөн'), '${v('blocked')}', null),
            ]),
            _Section(t('Заказы', 'Буйрутмалар'), [
              (t('Ждут откликов', 'Сунуш күтүүдө'), '${v('orders_open')}', null),
              (t('Мастер выбран', 'Уста тандалган'), '${v('orders_assigned')}', null),
              (t('Закрыты', 'Жабылган'), '${v('orders_closed')}', null),
              (t('Отменены', 'Жокко чыгарылган'), '${v('orders_cancelled')}', null),
              (t('Новых за неделю', 'Жумада жаңы'), '${v('orders_week')}', null),
            ]),
            _Section(t('Активность', 'Активдүүлүк'), [
              (t('Откликов', 'Сунуштар'), '${v('responses')}', perWeek('responses_week')),
              (t('Отзывов', 'Пикирлер'), '${v('reviews')}', null),
              (t('Сообщений за неделю', 'Жумадагы билдирүүлөр'), '${v('messages_week')}', null),
              (t('Новых жалоб', 'Жаңы даттануулар'), '${v('reports_new')}', null),
            ]),
          ],
        );
      },
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.title, required this.value, required this.note});

  final String title;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, w: 600)),
                const SizedBox(height: 2),
                Text(note, style: ts(12.5, color: C.muted, h: 1.35)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(value, style: ts(28, w: 700)),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);

  final String title;
  final List<(String, String, String?)> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: ts(17, w: 600)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: _card,
            child: Column(
              children: [
                for (final (label, value, note) in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(child: Text(label, style: ts(15))),
                        if (note != null) ...[
                          Text(note, style: ts(12.5, color: C.muted)),
                          const SizedBox(width: 10),
                        ],
                        Text(value, style: ts(16, w: 700)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────── Жалобы ─────────────

class _Reports extends StatefulWidget {
  const _Reports();

  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  bool _onlyNew = true;

  @override
  Widget build(BuildContext context) {
    return _Loader<List<AdminReport>>(
      key: ValueKey(_onlyNew),
      load: () => adminRepo.reports(onlyNew: _onlyNew),
      builder: (context, list, reload) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Row(
            children: [
              PickChip(label: t('Новые', 'Жаңылар'), selected: _onlyNew, onTap: () => setState(() => _onlyNew = true)),
              const SizedBox(width: 8),
              PickChip(label: t('Все', 'Баары'), selected: !_onlyNew, onTap: () => setState(() => _onlyNew = false)),
            ],
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Text(
                  _onlyNew
                      ? t('Новых жалоб нет', 'Жаңы даттануу жок')
                      : t('Жалоб пока не было', 'Азырынча даттануу болгон жок'),
                  style: ts(15, color: C.muted),
                  textAlign: TextAlign.center),
            ),
          for (final r in list) ...[_ReportCard(report: r, reload: reload), const SizedBox(height: 10)],
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.reload});

  final AdminReport report;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(reportKindLabel(r), style: ts(13, w: 600, color: C.muted))),
              Text(formatWhen(r.lastAt, DateTime.now()), style: ts(12.5, color: C.muted)),
            ],
          ),
          const SizedBox(height: 6),
          if (r.rating case final rating?) ...[Stars(rating: rating, size: 14), const SizedBox(height: 4)],
          Text(reportPreview(r), style: ts(15, h: 1.4)),
          const SizedBox(height: 6),
          Text(t('Автор: ${r.authorName}', 'Автор: ${r.authorName}'), style: ts(13.5, w: 500)),
          Wrap(
            children: [
              _Tag(t('Жалоб: ${r.count}', 'Даттануу: ${r.count}'), bg: C.orangeTint, fg: C.amber),
              for (final reason in r.reasons) _Tag(reasonLabel(reason)),
              if (r.hidden) _Tag(t('Скрыто', 'Жашырылган')),
              if (r.authorBlocked) _Tag(t('Автор заблокирован', 'Автор бөгөттөлгөн'), bg: C.redTint, fg: C.red),
              if (!r.isNew)
                _Tag(r.status == 'accepted'
                    ? t('Решено: скрыть', 'Чечим: жашыруу')
                    : t('Решено: оставить', 'Чечим: калтыруу')),
            ],
          ),
          for (final c in r.comments)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('«$c»', style: ts(13, color: C.muted, h: 1.35)),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: r.hidden ? t('Вернуть', 'Кайтаруу') : t('Оставить', 'Калтыруу'),
                  onTap: () =>
                      _run(context, () => adminRepo.resolve(r, hide: false), t('Оставлено', 'Калтырылды'), reload),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SecondaryButton(
                  label: t('Скрыть', 'Жашыруу'),
                  color: C.red,
                  onTap: () => _run(context, () => adminRepo.resolve(r, hide: true), t('Скрыто', 'Жашырылган'), reload),
                ),
              ),
            ],
          ),
          if (r.authorId != null && !r.authorBlocked) ...[
            const SizedBox(height: 8),
            SecondaryButton(
              label: t('Скрыть и заблокировать автора', 'Жашырып, авторду бөгөттөө'),
              color: C.red,
              onTap: () async {
                final ok = await _confirm(
                  context,
                  t('Скрыть и заблокировать автора?', 'Жашырып, авторду бөгөттөйсүзбү?'),
                  t('${r.authorName} пропадёт из каталога, не сможет создавать заказы, откликаться и писать в чат. ',
                          '${r.authorName} каталогдон жоголот, буйрутма түзө, сунуш бере жана чатка жаза албай калат. ') +
                      t('Разблокировать можно в разделе «Люди».', '«Колдонуучулар» бөлүмүнөн бөгөттөн чыгарса болот.'),
                  t('Заблокировать', 'Бөгөттөө'),
                  danger: true,
                );
                if (ok && context.mounted) {
                  await _run(context, () => adminRepo.resolve(r, hide: true, block: true),
                      t('Скрыто, автор заблокирован', 'Жашырылды, автор бөгөттөлдү'), reload);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────── Люди ─────────────

class _Users extends StatefulWidget {
  const _Users();

  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  final _q = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _query = v.trim()),
            style: ts(16),
            decoration: inputDecoration(
                hint: t('Имя или часть номера, затем «Найти»', 'Аты же номердин бир бөлүгү, анан «Табуу»')),
          ),
        ),
        Expanded(
          child: _Loader<List<AdminUser>>(
            key: ValueKey(_query),
            load: () => adminRepo.users(_query),
            builder: (context, list, reload) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: Text(t('Никого не нашли', 'Эч ким табылган жок'),
                        style: ts(15, color: C.muted), textAlign: TextAlign.center),
                  ),
                for (final u in list) ...[_UserCard(user: u, reload: reload), const SizedBox(height: 8)],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.reload});

  final AdminUser user;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final me = u.id == auth.account?.id;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _card,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u.name, style: ts(15.5, w: 600)),
                Text(formatPhone(u.phone), style: ts(13.5, color: C.muted)),
                Wrap(
                  children: [
                    if (u.isAdmin) _Tag(t('Админ', 'Админ')),
                    if (u.isExecutor) _Tag(t('Мастер', 'Уста')),
                    if (u.orders > 0) _Tag(t('Заказов: ${u.orders}', 'Буйрутма: ${u.orders}')),
                    if (u.reports > 0)
                      _Tag(t('Жалоб: ${u.reports}', 'Даттануу: ${u.reports}'), bg: C.orangeTint, fg: C.amber),
                    if (u.isBlocked) _Tag(t('Заблокирован', 'Бөгөттөлгөн'), bg: C.redTint, fg: C.red),
                  ],
                ),
              ],
            ),
          ),
          if (!me && !u.isAdmin)
            SizedBox(
              width: 132,
              child: SecondaryButton(
                label: u.isBlocked ? t('Разблокировать', 'Бөгөттөн чыгаруу') : t('Блок', 'Бөгөт'),
                color: u.isBlocked ? C.ink : C.red,
                onTap: () async {
                  final block = !u.isBlocked;
                  final ok = await _confirm(
                    context,
                    block
                        ? t('Заблокировать ${u.name}?', '${u.name} бөгөттөлсүнбү?')
                        : t('Разблокировать ${u.name}?', '${u.name} бөгөттөн чыгарылсынбы?'),
                    block
                        ? t('Пропадёт из каталога, его заказы скроются, не сможет откликаться, создавать заказы и писать в чат.',
                            'Каталогдон жоголот, буйрутмалары жашырылат, сунуш бере, буйрутма түзө жана чатка жаза албай калат.')
                        : t('Снова сможет пользоваться приложением как обычно.',
                            'Колдонмону кайрадан кадимкидей колдоно алат.'),
                    block ? t('Заблокировать', 'Бөгөттөө') : t('Разблокировать', 'Бөгөттөн чыгаруу'),
                    danger: block,
                  );
                  if (ok && context.mounted) {
                    await _run(context, () => adminRepo.setBlocked(u.id, block),
                        block ? t('Заблокирован', 'Бөгөттөлгөн') : t('Разблокирован', 'Бөгөттөн чыгарылды'), reload);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────── Заказы ─────────────

class _Orders extends StatefulWidget {
  const _Orders();

  @override
  State<_Orders> createState() => _OrdersState();
}

class _OrdersState extends State<_Orders> {
  bool _onlyHidden = false;

  static String _status(OrderStatus s) => switch (s) {
        OrderStatus.open => t('Ждёт откликов', 'Сунуш күтүүдө'),
        OrderStatus.assigned => t('Мастер выбран', 'Уста тандалган'),
        OrderStatus.closed => t('Закрыт', 'Жабылды'),
        OrderStatus.cancelled => t('Отменён', 'Жокко чыгарылды'),
      };

  @override
  Widget build(BuildContext context) {
    return _Loader<(List<AdminOrder>, CatalogData)>(
      key: ValueKey(_onlyHidden),
      load: () async {
        final r = await Future.wait([adminRepo.orders(onlyHidden: _onlyHidden), cachedCatalog()]);
        return (r[0] as List<AdminOrder>, r[1] as CatalogData);
      },
      builder: (context, data, reload) {
        final (list, cat) = data;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Row(
              children: [
                PickChip(
                    label: t('Последние 100', 'Акыркы 100'),
                    selected: !_onlyHidden,
                    onTap: () => setState(() => _onlyHidden = false)),
                const SizedBox(width: 8),
                PickChip(
                    label: t('Скрытые', 'Жашырылгандар'),
                    selected: _onlyHidden,
                    onTap: () => setState(() => _onlyHidden = true)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
                t('Скрытый заказ не видят мастера; заказчик видит его у себя как обычно.',
                    'Жашырылган буйрутманы усталар көрбөйт; буйрутмачы аны кадимкидей көрө берет.'),
                style: ts(13, color: C.muted, h: 1.35)),
            const SizedBox(height: 10),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child:
                    Text(t('Заказов нет', 'Буйрутма жок'), style: ts(15, color: C.muted), textAlign: TextAlign.center),
              ),
            for (final a in list) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                decoration: _card,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [cat.category(a.order.categoryId)?.name ?? '', a.customerName].join(' · '),
                            style: ts(12.5, w: 600, color: C.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(a.order.description,
                              style: ts(14.5, h: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                          Wrap(
                            children: [
                              _Tag(_status(a.order.status)),
                              _Tag(formatWhen(a.order.createdAt, DateTime.now())),
                              if (a.hidden) _Tag(t('Скрыт', 'Жашырылган'), bg: C.redTint, fg: C.red),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: !a.hidden,
                      activeThumbColor: C.pure,
                      activeTrackColor: C.greenMark,
                      onChanged: (visible) => _run(
                          context,
                          () => adminRepo.setOrderHidden(a.order.id, !visible),
                          visible
                              ? t('Заказ снова виден', 'Буйрутма кайра көрүнөт')
                              : t('Заказ скрыт', 'Буйрутма жашырылды'),
                          reload),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

// ───────────── Категории ─────────────

class _Categories extends StatelessWidget {
  const _Categories();

  @override
  Widget build(BuildContext context) {
    return _Loader<List<AdminCategory>>(
      load: adminRepo.categories,
      builder: (context, list, reload) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(
              t('Выключенная категория пропадает из каталога, заказов и анкет. Данные не удаляются.',
                  'Өчүрүлгөн категория каталогдон, буйрутмалардан жана анкеталардан жоголот. Маалыматтар сакталат.'),
              style: ts(13, color: C.muted, h: 1.35)),
          const SizedBox(height: 10),
          for (final c in list) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: _card,
              child: Row(
                children: [
                  Ic(c.icon, size: 20, color: c.isActive ? C.ink : C.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: ts(15, w: 500, color: c.isActive ? C.ink : C.muted)),
                        Text(
                            t('Мастеров: ${c.executors} · заказов: ${c.orders}',
                                'Уста: ${c.executors} · буйрутма: ${c.orders}'),
                            style: ts(12.5, color: C.muted)),
                      ],
                    ),
                  ),
                  Switch(
                    value: c.isActive,
                    activeThumbColor: C.pure,
                    activeTrackColor: C.greenMark,
                    onChanged: (v) async {
                      if (!v &&
                          !await _confirm(
                              context,
                              t('Выключить «${c.name}»?', '«${c.name}» өчүрүлсүнбү?'),
                              t('Категория пропадёт из каталога и выбора в заказах. Мастера и заказы останутся.',
                                  'Категория каталогдон жана буйрутмадагы тандоодон жоголот. Усталар жана буйрутмалар калат.'),
                              t('Выключить', 'Өчүрүү'),
                              danger: true)) {
                        return;
                      }
                      if (context.mounted) {
                        await _run(
                            context,
                            () => adminRepo.setCategoryActive(c.id, v),
                            v
                                ? t('Категория включена', 'Категория күйгүзүлдү')
                                : t('Категория выключена', 'Категория өчүрүлдү'),
                            reload);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
