-- Заказы, этап 2: отклики мастеров, выбор исполнителя, обмен номерами, закрытие заказа.
--
-- Путь заказа: open (ждёт откликов) → assigned (мастер выбран) → closed (работа сделана).
-- Отменить можно открытый заказ и заказ с выбранным мастером.
-- Отклик — цена и сообщение. Один на мастера и заказ, его можно поправить или отозвать, пока заказ открыт.
-- Номера телефонов видны только двум сторонам и только после выбора исполнителя.
-- Менять всё это можно только через функции ниже.

alter table public.orders drop constraint orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status in ('open', 'assigned', 'closed', 'cancelled'));
alter table public.orders
  add column selected_executor_id uuid references public.executors(id) on delete set null,
  add column selected_at timestamptz,
  add column closed_at timestamptz;

create table public.responses (
  id           bigserial primary key,
  order_id     bigint not null references public.orders(id) on delete cascade,
  executor_id  uuid not null references public.executors(id) on delete cascade,
  price        integer not null check (price between 1 and 100000000),
  message      text not null check (char_length(message) between 2 and 1000),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (order_id, executor_id)
);
create index responses_executor on public.responses (executor_id, created_at desc);

create trigger responses_touch before update on public.responses
  for each row execute function public.touch_updated_at();

alter table public.responses enable row level security;

-- Проверки без правил доступа: иначе правила заказов и откликов ссылались бы друг на друга по кругу.
create function public.is_order_customer(oid bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.orders where id = oid and customer_id = auth.uid())
$$;
create function public.has_responded(oid bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.responses where order_id = oid and executor_id = auth.uid())
$$;
revoke execute on function public.is_order_customer(bigint) from public, anon;
revoke execute on function public.has_responded(bigint) from public, anon;
grant execute on function public.is_order_customer(bigint) to authenticated;
grant execute on function public.has_responded(bigint) to authenticated;

-- Отклик видят его автор и заказчик. Писать напрямую нельзя.
create policy "read" on public.responses for select using (
  executor_id = auth.uid() or public.is_order_customer(order_id) or public.is_admin()
);

-- Заказ теперь видит и тот, кто на него откликнулся, даже после выбора и закрытия:
-- так мастер узнаёт, выбрали ли его. Фото заказа видны тем же людям (правило фото опирается на это).
drop policy "read" on public.orders;
create policy "read" on public.orders for select using (
  customer_id = auth.uid()
  or public.is_admin()
  or public.has_responded(id)
  or (
    status = 'open' and not is_hidden
    and exists (select 1 from public.executors e where e.id = auth.uid())
    and (not is_direct or target_executor_id = auth.uid())
    and not exists (select 1 from public.profiles p where p.id = customer_id and p.is_blocked)
  )
);

-- Сколько откликов у заказа. Считает все, а не только видимые вызывающему.
create function public.order_responses_count(oid bigint) returns integer
language sql stable security definer set search_path = '' as $$
  select count(*)::integer from public.responses where order_id = oid
$$;
revoke execute on function public.order_responses_count(bigint) from public, anon;
grant execute on function public.order_responses_count(bigint) to authenticated;

create or replace function public.order_json(o public.orders) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'id', o.id,
    'customer_id', o.customer_id,
    'category_id', o.category_id,
    'description', o.description,
    'district_id', o.district_id,
    'budget_kind', o.budget_kind,
    'budget_min', o.budget_min,
    'budget_max', o.budget_max,
    'is_urgent', o.is_urgent,
    'is_direct', o.is_direct,
    'target_executor_id', o.target_executor_id,
    'status', o.status,
    'selected_executor_id', o.selected_executor_id,
    'selected_at', o.selected_at,
    'closed_at', o.closed_at,
    'responses_count', public.order_responses_count(o.id),
    'created_at', o.created_at,
    'photos', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'path', path) order by sort, id)
                        from public.order_photos where order_id = o.id), '[]'::jsonb)
  )
$$;

create function public.response_json(r public.responses) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'id', r.id,
    'order_id', r.order_id,
    'executor_id', r.executor_id,
    'price', r.price,
    'message', r.message,
    'created_at', r.created_at,
    'updated_at', r.updated_at
  )
$$;

-- ───────────── Мастеру ─────────────

-- Лента: открытые заказы по его специальностям и прямые заказы ему. Свои заказы не показываются.
-- К каждому — его отклик, если он уже есть.
create function public.order_feed() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(
           public.order_json(o) || jsonb_build_object('my_response',
             (select public.response_json(r) from public.responses r
              where r.order_id = o.id and r.executor_id = auth.uid()))
           order by o.created_at desc), '[]'::jsonb)
  from public.orders o
  where o.id in (
    select x.id from public.orders x
    where x.status = 'open'
      and x.customer_id <> auth.uid()
      and (x.target_executor_id = auth.uid()
           or (not x.is_direct and x.category_id in
                 (select category_id from public.executor_categories where executor_id = auth.uid())))
    order by x.created_at desc
    limit 200
  )
$$;

-- Свои отклики вместе с заказами, новые сверху.
create function public.my_responses() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.response_json(r) || jsonb_build_object('order', public.order_json(o))
                            order by r.created_at desc), '[]'::jsonb)
  from public.responses r
  join public.orders o on o.id = r.order_id
  where r.executor_id = auth.uid()
$$;

-- Откликнуться или поправить свой отклик, пока заказ открыт.
create function public.send_response(payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  oid bigint := (payload ->> 'order_id')::bigint;
  p integer := (payload ->> 'price')::integer;
  msg text := btrim(coalesce(payload ->> 'message', ''));
  o public.orders;
  r public.responses;
  is_new boolean;
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  if (select is_blocked from public.profiles where id = uid) then
    raise exception 'Аккаунт заблокирован' using errcode = '42501';
  end if;
  if not exists (select 1 from public.executors where id = uid and is_active) then
    raise exception 'Откликаться можно с включённой анкетой мастера' using errcode = '22023';
  end if;
  select * into o from public.orders where id = oid for update;
  if o.id is null or o.is_hidden
     or exists (select 1 from public.profiles where id = o.customer_id and is_blocked) then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if o.status <> 'open' then
    raise exception 'Заказчик уже выбрал исполнителя или отменил заказ' using errcode = '22023';
  end if;
  if o.customer_id = uid then
    raise exception 'Это ваш заказ' using errcode = '22023';
  end if;
  if o.is_direct and o.target_executor_id is distinct from uid then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if not o.is_direct and not exists (select 1 from public.executor_categories
                                     where executor_id = uid and category_id = o.category_id) then
    raise exception 'Этой специальности нет в вашей анкете' using errcode = '22023';
  end if;
  if coalesce(p, 0) <= 0 or p > 100000000 then
    raise exception 'Укажите цену' using errcode = '22023';
  end if;
  if char_length(msg) < 2 then
    raise exception 'Напишите пару слов заказчику' using errcode = '22023';
  end if;
  if char_length(msg) > 1000 then
    raise exception 'Сообщение длиннее 1000 знаков' using errcode = '22023';
  end if;

  is_new := not exists (select 1 from public.responses where order_id = oid and executor_id = uid);
  insert into public.responses (order_id, executor_id, price, message)
  values (oid, uid, p, msg)
  on conflict (order_id, executor_id) do update set price = excluded.price, message = excluded.message
  returning * into r;
  if is_new then
    insert into public.events (user_id, name, props)
      values (uid, 'response_sent', jsonb_build_object('order_id', oid, 'response_id', r.id, 'price', p));
  end if;
  return public.response_json(r);
end $$;

-- Отозвать свой отклик, пока заказ открыт.
create function public.withdraw_response(order_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.responses r
  using public.orders o
  where r.order_id = withdraw_response.order_id and r.executor_id = auth.uid()
    and o.id = r.order_id and o.status = 'open';
  if not found then
    raise exception 'Отклик уже нельзя отозвать' using errcode = '22023';
  end if;
end $$;

-- ───────────── Заказчику ─────────────

-- Отклики на свой заказ: цена, сообщение и мастер целиком (рейтинг, значок, фото).
create function public.order_responses(order_id bigint) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(public.response_json(r) || jsonb_build_object('executor', public.executor_json(e, p))
                            order by r.created_at), '[]'::jsonb)
  from public.responses r
  join public.orders o on o.id = r.order_id
  join public.executors e on e.id = r.executor_id
  join public.profiles p on p.id = e.id
  where r.order_id = order_responses.order_id
    and o.customer_id = auth.uid()
    and not p.is_blocked
$$;

-- Выбрать исполнителя из откликнувшихся. Приём откликов закрывается, номера открываются.
create function public.select_executor(order_id bigint, executor_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
begin
  if not exists (select 1 from public.responses r
                 where r.order_id = select_executor.order_id and r.executor_id = select_executor.executor_id) then
    raise exception 'Этот мастер не откликался на заказ' using errcode = '22023';
  end if;
  update public.orders set status = 'assigned', selected_executor_id = select_executor.executor_id,
                           selected_at = now()
  where id = select_executor.order_id and customer_id = uid and status = 'open'
  returning * into o;
  if o.id is null then
    raise exception 'Исполнителя уже выбрали или заказ отменён' using errcode = '22023';
  end if;
  insert into public.events (user_id, name, props)
    values (uid, 'executor_selected', jsonb_build_object('order_id', o.id, 'executor_id', o.selected_executor_id));
  return public.order_json(o);
end $$;

-- Работа сделана: закрыть заказ с выбранным мастером.
create function public.close_order(order_id bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
begin
  update public.orders set status = 'closed', closed_at = now()
  where id = close_order.order_id and customer_id = uid and status = 'assigned'
  returning * into o;
  if o.id is null then
    raise exception 'Закрыть можно только заказ с выбранным мастером' using errcode = '22023';
  end if;
  insert into public.events (user_id, name, props)
    values (uid, 'order_closed', jsonb_build_object('order_id', o.id, 'executor_id', o.selected_executor_id));
  return public.order_json(o);
end $$;

-- Отменить теперь можно и заказ с выбранным мастером: «не договорились».
create or replace function public.cancel_order(order_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  update public.orders set status = 'cancelled'
  where id = cancel_order.order_id and customer_id = uid and status in ('open', 'assigned');
  if not found then
    raise exception 'Этот заказ уже нельзя отменить' using errcode = '22023';
  end if;
  insert into public.events (user_id, name, props)
    values (uid, 'order_cancelled', jsonb_build_object('order_id', cancel_order.order_id));
end $$;

-- ───────────── Обмен номерами ─────────────

-- Имя и номер второй стороны. Только заказчику и выбранному мастеру, только после выбора.
create function public.order_contact(order_id bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
  other uuid;
  result jsonb;
begin
  select * into o from public.orders where id = order_contact.order_id;
  if o.id is null or o.status not in ('assigned', 'closed') then
    raise exception 'Номер откроется после выбора исполнителя' using errcode = '22023';
  end if;
  if uid = o.customer_id then
    other := o.selected_executor_id;
  elsif uid = o.selected_executor_id then
    other := o.customer_id;
  else
    raise exception 'Номер откроется после выбора исполнителя' using errcode = '22023';
  end if;
  if other is null then
    raise exception 'Мастер удалил аккаунт' using errcode = '22023';
  end if;
  select jsonb_build_object('first_name', p.first_name, 'last_name', p.last_name, 'phone', u.phone)
    into result
  from public.profiles p join auth.users u on u.id = p.id
  where p.id = other;
  if not exists (select 1 from public.events
                 where user_id = uid and name = 'contact_opened' and props ->> 'order_id' = o.id::text) then
    insert into public.events (user_id, name, props)
      values (uid, 'contact_opened', jsonb_build_object('order_id', o.id));
  end if;
  return result;
end $$;

revoke execute on function public.order_feed() from public, anon;
revoke execute on function public.my_responses() from public, anon;
revoke execute on function public.send_response(jsonb) from public, anon;
revoke execute on function public.withdraw_response(bigint) from public, anon;
revoke execute on function public.order_responses(bigint) from public, anon;
revoke execute on function public.select_executor(bigint, uuid) from public, anon;
revoke execute on function public.close_order(bigint) from public, anon;
revoke execute on function public.order_contact(bigint) from public, anon;
grant execute on function public.order_feed() to authenticated;
grant execute on function public.my_responses() to authenticated;
grant execute on function public.send_response(jsonb) to authenticated;
grant execute on function public.withdraw_response(bigint) to authenticated;
grant execute on function public.order_responses(bigint) to authenticated;
grant execute on function public.select_executor(bigint, uuid) to authenticated;
grant execute on function public.close_order(bigint) to authenticated;
grant execute on function public.order_contact(bigint) to authenticated;
