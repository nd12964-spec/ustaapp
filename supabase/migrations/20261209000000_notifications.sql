-- Уведомления внутри приложения. Их создаёт сама база по событиям, приложение только читает.
--
-- По ТЗ: мастеру — новый заказ в его категориях, прямой заказ ему, его выбрали;
-- заказчику — новый отклик. Сверх ТЗ: мастеру — выбрали другого (чтобы не ждал зря),
-- заказчику — «Работа выполнена?» через 3 дня после выбора мастера.
-- Пуш на закрытый телефон добавит следующий этап (нужен Firebase): он будет отправлять эти же записи.

create table public.notifications (
  id          bigserial primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  kind        text not null check (kind in
                ('new_order', 'direct_order', 'new_response', 'selected', 'not_selected', 'close_reminder')),
  order_id    bigint references public.orders(id) on delete cascade,
  title       text not null check (char_length(title) <= 120),
  body        text not null default '' check (char_length(body) <= 300),
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index notifications_user on public.notifications (user_id, id desc);
create unique index notifications_once on public.notifications (user_id, kind, order_id)
  where kind in ('selected', 'not_selected', 'close_reminder', 'new_order', 'direct_order');

alter table public.notifications enable row level security;
create policy "own read" on public.notifications for select using (user_id = auth.uid());

-- Мгновенная доставка в открытое приложение (правило выше действует и здесь).
alter publication supabase_realtime add table public.notifications;

-- Коротко: первые 90 знаков текста одной строкой.
create function public.snippet(t text, n integer default 90) returns text
language sql immutable as $$
  select case when char_length(x) <= n then x else left(x, n - 1) || '…' end
  from (select regexp_replace(btrim(t), '\s+', ' ', 'g') as x) s
$$;

create function public.som(n integer) returns text
language sql immutable as $$
  select regexp_replace(n::text, '(\d)(?=(\d{3})+$)', '\1 ', 'g') || ' сом'
$$;

-- ───────────── Кто что получает ─────────────

-- Новый заказ: прямой — только адресату, обычный — всем включённым мастерам этой категории.
create function public.notify_new_order() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  cat text := (select name_ru from public.categories where id = new.category_id);
  dist text := (select name_ru from public.districts where id = new.district_id);
  txt text := public.snippet(new.description) || ' · ' || dist;
begin
  if new.is_direct then
    if new.target_executor_id is not null then
      insert into public.notifications (user_id, kind, order_id, title, body)
      values (new.target_executor_id, 'direct_order', new.id, 'Вам лично: заказ «' || cat || '»', txt)
      on conflict do nothing;
    end if;
  else
    insert into public.notifications (user_id, kind, order_id, title, body)
    select e.id, 'new_order', new.id,
           case when new.is_urgent then 'Срочный заказ: ' else 'Новый заказ: ' end || cat, txt
    from public.executors e
    join public.executor_categories ec on ec.executor_id = e.id and ec.category_id = new.category_id
    join public.profiles p on p.id = e.id
    where e.is_active and not p.is_blocked and e.id <> new.customer_id
    on conflict do nothing;
  end if;
  return null;
end $$;
create trigger orders_notify_new after insert on public.orders
  for each row execute function public.notify_new_order();

-- Новый отклик — заказчику. Правка отклика уведомления не создаёт.
create function public.notify_new_response() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  who text;
  customer uuid := (select customer_id from public.orders where id = new.order_id);
begin
  select btrim(p.first_name || ' ' || coalesce(left(nullif(btrim(p.last_name), ''), 1) || '.', ''))
    into who from public.profiles p where p.id = new.executor_id;
  insert into public.notifications (user_id, kind, order_id, title, body)
  values (customer, 'new_response', new.order_id, 'Новый отклик: ' || public.som(new.price),
          coalesce(nullif(who, ''), 'Мастер') || ': ' || public.snippet(new.message));
  return null;
end $$;
create trigger responses_notify after insert on public.responses
  for each row execute function public.notify_new_response();

-- Выбран исполнитель: ему — «вас выбрали», остальным откликнувшимся — «выбрали другого».
create function public.notify_selected() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'assigned' and old.status = 'open' and new.selected_executor_id is not null then
    insert into public.notifications (user_id, kind, order_id, title, body)
    values (new.selected_executor_id, 'selected', new.id, 'Вас выбрали исполнителем',
            'Номер заказчика открыт. ' || public.snippet(new.description, 70))
    on conflict do nothing;
    insert into public.notifications (user_id, kind, order_id, title, body)
    select r.executor_id, 'not_selected', new.id, 'Заказчик выбрал другого мастера',
           public.snippet(new.description, 70)
    from public.responses r
    where r.order_id = new.id and r.executor_id <> new.selected_executor_id
    on conflict do nothing;
  end if;
  return null;
end $$;
create trigger orders_notify_selected after update of status on public.orders
  for each row execute function public.notify_selected();

-- «Работа выполнена?» заказчику через 3 дня после выбора. Запускается по расписанию раз в день.
create function public.send_close_reminders() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  n integer;
begin
  insert into public.notifications (user_id, kind, order_id, title, body)
  select o.customer_id, 'close_reminder', o.id, 'Работа выполнена?',
         'Если мастер закончил, закройте заказ: ' || public.snippet(o.description, 60)
  from public.orders o
  where o.status = 'assigned' and o.selected_at < now() - interval '3 days'
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_close_reminders() from public, anon, authenticated;

create extension if not exists pg_cron with schema pg_catalog;
-- 04:00 UTC = 10:00 в Бишкеке.
select cron.schedule('close-reminders', '0 4 * * *', 'select public.send_close_reminders()');

-- ───────────── Для приложения ─────────────

create function public.my_notifications() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', n.id, 'kind', n.kind, 'order_id', n.order_id, 'title', n.title, 'body', n.body,
           'read', n.read_at is not null, 'created_at', n.created_at) order by n.id desc), '[]'::jsonb)
  from (select * from public.notifications where user_id = auth.uid() order by id desc limit 100) n
$$;

-- Отметить прочитанными все свои уведомления до этого номера включительно.
create function public.mark_notifications_read(up_to bigint) returns void
language sql security definer set search_path = '' as $$
  update public.notifications set read_at = now()
  where user_id = auth.uid() and id <= up_to and read_at is null
$$;

revoke execute on function public.my_notifications() from public, anon;
revoke execute on function public.mark_notifications_read(bigint) from public, anon;
grant execute on function public.my_notifications() to authenticated;
grant execute on function public.mark_notifications_read(bigint) to authenticated;
