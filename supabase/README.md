# Сервер USTATAP на Supabase

Supabase — готовый облачный сервис: база данных, вход по номеру, хранилище файлов и серверные функции в одном месте. Свой сервер не пишем.

Что здесь лежит:

- `migrations/` — устройство базы: таблицы, правила доступа, функции. Применяются по порядку.
- `seed.sql` — начальные справочники: 18 категорий и районы Бишкека.
- `functions/send-code` — доставляет код входа: сначала в Telegram, если Telegram нет — по SMS.
- `migrations/20261203000000_work_photos.sql` — хранилище фото работ `work-photos` и правила доступа к нему. Создавать хранилище руками не нужно.
- `migrations/20261206000000_orders.sql` — заказы, их фото и закрытое хранилище `order-photos`. Писать заказы можно только через функции `save_order` и `cancel_order`.
- `migrations/20261207000000_listings.sql` — объявления мастеров, их фото и публичное хранилище `listing-photos`. Писать объявления можно только через функции `save_listing` и `delete_listing`.
- `migrations/20261208000000_responses.sql` — отклики, выбор исполнителя, закрытие заказа и выдача номеров только двум сторонам после выбора (`order_contact`).
- `migrations/20261209000000_notifications.sql` — уведомления внутри приложения: создаются триггерами по событиям, доставляются через Realtime; напоминание «Работа выполнена?» раз в день через pg_cron.
- `migrations/20261210000000_push.sql`, `20261210000100_push_fix.sql` — телефоны для пушей (`device_tokens`, функции `register_device`, `unregister_device`) и вызов `send-push` на каждое новое уведомление. Адрес функции и общий секрет лежат в Vault (`push_function_url`, `push_hook_secret`); без них пуши молча не отправляются.
- `functions/send-push` — отправка пуша через Firebase. Разворачивать с `--no-verify-jwt`. Секреты: `PUSH_HOOK_SECRET` (тот же, что в Vault) и `FCM_SERVICE_ACCOUNT` (JSON служебного ключа Firebase целиком). Без `FCM_SERVICE_ACCOUNT` отвечает «firebase is not configured».
- `migrations/20261211000000_reviews.sql`, `20261211000100_rating_guard.sql` — отзывы, ответы мастера, жалобы (`reports`) и пересчёт рейтинга. Защита полей мастера теперь различает прямые запросы приложения и функции базы.
- `migrations/20261212000000_chat.sql` — чат по заказу (`messages`, закрытое хранилище `chat-photos`, `send_message`, `chat_messages`, `my_chats`, `mark_chat_read`, `report_message`) и уведомление «Новое сообщение».
- `migrations/20261213000000_admin.sql` — админка: `admin_stats`, `admin_reports`, `admin_resolve_report`, `admin_users`, `admin_set_blocked`, `admin_orders`, `admin_set_order_hidden`, `admin_categories`, `admin_set_category_active`. Все требуют `profiles.is_admin = true`; админа назначают вручную в SQL-редакторе Supabase.
- `functions/delete-account` — удаляет аккаунт по просьбе пользователя вместе с фото.

Пока ключи не подключены, приложение работает в демо-режиме: данные выдуманы, код входа всегда `123456`.

## Подключение: что сделать один раз

### 1. Создать проект (делает Диас)

1. Зарегистрироваться на supabase.com, нажать **New project**.
2. Регион — **Frankfurt (eu-central-1)**, ближайший к Бишкеку. Перед сбором паспортов спросить юриста про место хранения данных (Цифровой кодекс КР).
3. Тариф Free подходит для закрытого теста. Важно: бесплатный проект засыпает, если неделю им никто не пользуется.
4. Пароль базы сохранить в менеджере паролей. В чат его не присылать.
5. В **Project Settings → API Keys** скопировать **Project URL** и **Publishable key** (начинается с `sb_publishable_`). Эти два значения публичные, их можно прислать в чат — они встраиваются в приложение.

### 2. Применить базу

Через **SQL Editor** выполнить по очереди содержимое файлов:

1. `migrations/20261130000000_init.sql`
2. `migrations/20261130000100_catalog_functions.sql`
3. `seed.sql`

Или через Supabase CLI: `supabase link` и `supabase db push`, затем `seed.sql`.

### 3. Включить вход по номеру

1. **Authentication → Sign In / Providers → Phone**: включить.
2. **Authentication → Hooks → Send SMS hook**: включить, тип **HTTPS**, адрес функции `send-code` (появится после шага 4). Нажать **Generate secret**, скопировать (вид `v1,whsec_...`).
3. **Authentication → Rate Limits**: по умолчанию разрешено мало кодов в час на весь проект. Для теста с 20 мастерами поднять до 100 в час.

### 4. Серверные функции

```bash
supabase functions deploy send-code --no-verify-jwt
supabase functions deploy delete-account
```

`--no-verify-jwt` у `send-code` нужен, потому что её вызывает сам Supabase, а не пользователь. Защита там — подпись хука.

Секреты (**Edge Functions → Secrets**):

| Имя | Откуда |
|---|---|
| `SEND_SMS_HOOK_SECRET` | из шага 3.2 |
| `TELEGRAM_GATEWAY_TOKEN` | gateway.telegram.org → настройки аккаунта |

### 5. Telegram Gateway (код в Telegram)

Официальный сервис Telegram для кодов подтверждения: код приходит в Telegram по номеру телефона, бот не нужен.

- Цена: около **$0,01 за доставленный код**. Если код не доставлен за 5 минут, деньги возвращаются. Если у человека нет Telegram, проверка бесплатна.
- Баланс пополняется заранее, вернуть его нельзя. Для теста хватит $5–10: это 500–1000 входов.
- Отправка на собственный номер владельца аккаунта бесплатна, на нём можно проверить всё до пополнения.

### 6. SMS — запасной путь (ещё не выбран)

Если у человека нет Telegram, код должен прийти по SMS. Провайдер пока не выбран, поэтому без Telegram войти сейчас нельзя. Кандидаты — местные SMS-агрегаторы или международные (Twilio и подобные). Для договора с местным провайдером обычно нужно юрлицо.

### 7. Собрать приложение с ключами

```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_xxxx
```

### 8. Назначить себя админом

После первого входа в приложение выполнить в SQL Editor (номер без плюса):

```sql
update public.profiles set is_admin = true
where id = (select id from auth.users where phone = '996555123456');
```
