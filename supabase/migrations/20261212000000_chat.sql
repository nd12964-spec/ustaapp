-- Чат по заказу между заказчиком и выбранным мастером: текст и фото, прочтение, жалоба на сообщение.
-- Открывается после выбора исполнителя (по ТЗ). Писать можно, пока заказ в работе или закрыт;
-- в отменённом заказе переписка только читается. Фото — в закрытом хранилище chat-photos,
-- по пути <отправитель>/<заказ>/<случайное имя>.jpg. Писать можно только через функции ниже.

create table public.messages (
  id          bigserial primary key,
  order_id    bigint not null references public.orders(id) on delete cascade,
  sender_id   uuid not null references public.profiles(id) on delete cascade,
  text        text not null default '' check (char_length(text) <= 2000),
  photo_path  text,
  read_at     timestamptz,       -- когда прочитал получатель
  is_hidden   boolean not null default false,
  created_at  timestamptz not null default now(),
  check (char_length(btrim(text)) > 0 or photo_path is not null)
);
create index messages_order on public.messages (order_id, id);
create index messages_unread on public.messages (order_id, sender_id) where read_at is null;

alter table public.messages enable row level security;

-- Участник чата: заказчик или выбранный мастер, и только когда мастер уже выбран.
create function public.is_chat_member(oid bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.orders o
                 where o.id = oid and o.selected_executor_id is not null
                   and auth.uid() in (o.customer_id, o.selected_executor_id))
$$;
revoke execute on function public.is_chat_member(bigint) from public, anon;
grant execute on function public.is_chat_member(bigint) to authenticated;

create policy "members read" on public.messages for select
  using (not is_hidden and public.is_chat_member(order_id) or public.is_admin());

-- Мгновенная доставка в открытый чат (правило выше действует и здесь).
alter publication supabase_realtime add table public.messages;

-- ───────────── Фото в чате: закрытое хранилище ─────────────

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-photos', 'chat-photos', false, 3145728, array['image/jpeg'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Загружать можно в свою папку, в чат своего заказа, не больше 100 файлов на заказ от одного человека.
create function public.can_upload_chat_photo(path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select split_part(path, '/', 2) ~ '^[0-9]{1,18}$'
     and exists (select 1 from public.orders o
                 where o.id = split_part(path, '/', 2)::bigint
                   and o.status in ('assigned', 'closed')
                   and auth.uid() in (o.customer_id, o.selected_executor_id))
     and (select count(*) from storage.objects
          where bucket_id = 'chat-photos'
            and name like split_part(path, '/', 1) || '/' || split_part(path, '/', 2) || '/%') < 100
$$;
revoke execute on function public.can_upload_chat_photo(text) from public, anon;
grant execute on function public.can_upload_chat_photo(text) to authenticated;

create policy "chat photos: read" on storage.objects for select to authenticated using (
  bucket_id = 'chat-photos'
  and split_part(name, '/', 2) ~ '^[0-9]{1,18}$'
  and public.is_chat_member(split_part(name, '/', 2)::bigint)
);
create policy "chat photos: upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'chat-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.can_upload_chat_photo(name)
);
create policy "chat photos: delete" on storage.objects for delete to authenticated
  using (bucket_id = 'chat-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ───────────── Уведомления и жалобы ─────────────

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('new_order', 'direct_order', 'new_response', 'selected', 'not_selected', 'close_reminder', 'new_review',
   'new_message'));

alter table public.reports drop constraint reports_target_kind_check;
alter table public.reports add constraint reports_target_kind_check check (target_kind in ('review', 'message'));

-- Новое сообщение — второй стороне. Пока прошлое уведомление о чате не прочитано, новое не создаём,
-- а обновляем старое: десять сообщений подряд не дадут десяти пушей.
create function public.notify_new_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders;
  rcpt uuid;
  who text;
  txt text := case when btrim(new.text) = '' then '📷 Фото' else public.snippet(new.text) end;
begin
  select * into o from public.orders where id = new.order_id;
  rcpt := case when new.sender_id = o.customer_id then o.selected_executor_id else o.customer_id end;
  if rcpt is null then
    return null;
  end if;
  select btrim(p.first_name || ' ' || coalesce(left(nullif(btrim(p.last_name), ''), 1) || '.', ''))
    into who from public.profiles p where p.id = new.sender_id;
  update public.notifications n set body = coalesce(nullif(who, ''), 'Собеседник') || ': ' || txt
  where n.user_id = rcpt and n.kind = 'new_message' and n.order_id = o.id and n.read_at is null;
  if not found then
    insert into public.notifications (user_id, kind, order_id, title, body)
    values (rcpt, 'new_message', o.id, 'Новое сообщение', coalesce(nullif(who, ''), 'Собеседник') || ': ' || txt);
  end if;
  return null;
end $$;
create trigger messages_notify after insert on public.messages
  for each row execute function public.notify_new_message();

-- ───────────── Для приложения ─────────────

create function public.message_json(m public.messages) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'id', m.id, 'order_id', m.order_id, 'sender_id', m.sender_id, 'text', m.text,
    'photo_path', m.photo_path, 'read_at', m.read_at, 'created_at', m.created_at)
$$;

-- Отправить сообщение: текст и/или фото (файл уже загружен в свою папку этого заказа).
create function public.send_message(order_id bigint, body text default '', photo_path text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
  t text := btrim(coalesce(send_message.body, ''));
  m public.messages;
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  if (select is_blocked from public.profiles where id = uid) then
    raise exception 'Аккаунт заблокирован' using errcode = '42501';
  end if;
  select * into o from public.orders where id = send_message.order_id;
  if o.id is null or o.selected_executor_id is null or uid not in (o.customer_id, o.selected_executor_id) then
    raise exception 'Чат не найден' using errcode = '22023';
  end if;
  if o.status not in ('assigned', 'closed') then
    raise exception 'Заказ отменён, писать в этот чат больше нельзя' using errcode = '22023';
  end if;
  if char_length(t) > 2000 then
    raise exception 'Сообщение длиннее 2000 знаков' using errcode = '22023';
  end if;
  if send_message.photo_path is not null
     and send_message.photo_path !~ ('^' || uid::text || '/' || o.id::text || '/[A-Za-z0-9_-]+\.jpg$') then
    raise exception 'Неверный путь к фото' using errcode = '22023';
  end if;
  if t = '' and send_message.photo_path is null then
    raise exception 'Пустое сообщение' using errcode = '22023';
  end if;
  insert into public.messages (order_id, sender_id, text, photo_path)
  values (o.id, uid, t, send_message.photo_path)
  returning * into m;
  return public.message_json(m);
end $$;

-- Переписка по заказу, старые сверху. Последние 300 сообщений.
create function public.chat_messages(order_id bigint) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.message_json(m) order by m.id), '[]'::jsonb)
  from (select * from public.messages x
        where x.order_id = chat_messages.order_id and not x.is_hidden
        order by x.id desc limit 300) m
$$;

-- Прочитал: всё, что прислала вторая сторона, и уведомления об этом чате.
create function public.mark_chat_read(order_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_chat_member(mark_chat_read.order_id) then
    return;
  end if;
  update public.messages m set read_at = now()
  where m.order_id = mark_chat_read.order_id and m.sender_id <> auth.uid() and m.read_at is null;
  update public.notifications n set read_at = now()
  where n.user_id = auth.uid() and n.kind = 'new_message' and n.order_id = mark_chat_read.order_id
    and n.read_at is null;
end $$;

-- Мои чаты: заказы с выбранным мастером, где я заказчик или этот мастер. Новые разговоры сверху.
create function public.my_chats() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(c order by (c ->> 'sort_at') desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'order_id', o.id,
      'category_id', o.category_id,
      'description', o.description,
      'status', o.status,
      'i_am_customer', o.customer_id = auth.uid(),
      'other_name', (select btrim(p.first_name || ' ' || coalesce(left(nullif(btrim(p.last_name), ''), 1) || '.', ''))
                     from public.profiles p
                     where p.id = case when o.customer_id = auth.uid() then o.selected_executor_id else o.customer_id end),
      'last', (select public.message_json(m) from public.messages m
               where m.order_id = o.id and not m.is_hidden order by m.id desc limit 1),
      'unread', (select count(*) from public.messages m
                 where m.order_id = o.id and m.sender_id <> auth.uid() and m.read_at is null and not m.is_hidden),
      'sort_at', coalesce((select max(m.created_at) from public.messages m where m.order_id = o.id), o.selected_at)
    ) c
    from public.orders o
    where o.selected_executor_id is not null and auth.uid() in (o.customer_id, o.selected_executor_id)
  ) s
$$;

-- Пожаловаться на сообщение второй стороны.
create function public.report_message(message_id bigint, reason text, comment text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  m public.messages;
begin
  select * into m from public.messages where id = report_message.message_id;
  if m.id is null or m.sender_id = uid or not public.is_chat_member(m.order_id) then
    raise exception 'Сообщение не найдено' using errcode = '22023';
  end if;
  insert into public.reports (reporter_id, target_kind, target_id, reason, comment)
  values (uid, 'message', m.id, report_message.reason, left(btrim(coalesce(report_message.comment, '')), 500))
  on conflict on constraint reports_reporter_id_target_kind_target_id_key do nothing;
end $$;

revoke execute on function public.send_message(bigint, text, text) from public, anon;
revoke execute on function public.chat_messages(bigint) from public, anon;
revoke execute on function public.mark_chat_read(bigint) from public, anon;
revoke execute on function public.my_chats() from public, anon;
revoke execute on function public.report_message(bigint, text, text) from public, anon;
grant execute on function public.send_message(bigint, text, text) to authenticated;
grant execute on function public.chat_messages(bigint) to authenticated;
grant execute on function public.mark_chat_read(bigint) to authenticated;
grant execute on function public.my_chats() to authenticated;
grant execute on function public.report_message(bigint, text, text) to authenticated;
