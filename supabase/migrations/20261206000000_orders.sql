-- Заказы, этап 1: создание, правка, отмена, фото заказа, прямой заказ мастеру.
-- Отклики, выбор исполнителя и закрытие добавит следующая миграция.
--
-- Кто видит заказ: сам заказчик, админ и любой исполнитель, пока заказ открыт.
-- Прямой заказ видит только тот мастер, которому он отправлен. Точного адреса в заказе нет, только район.
-- Менять заказ можно только через функции ниже: прямой записи в таблицу у приложения нет.

create table public.orders (
  id                  bigserial primary key,
  customer_id         uuid not null references public.profiles(id) on delete cascade,
  category_id         smallint not null references public.categories(id),
  description         text not null check (char_length(description) between 10 and 2000),
  district_id         smallint not null references public.districts(id),
  budget_kind         text not null check (budget_kind in ('fixed', 'range', 'offer')),
  budget_min          integer check (budget_min > 0),
  budget_max          integer check (budget_max > 0),
  is_urgent           boolean not null default false,
  -- Прямой заказ. Если мастер удалит аккаунт, ссылка обнулится, а заказ останется прямым и невидимым другим.
  is_direct           boolean not null default false,
  target_executor_id  uuid references public.executors(id) on delete set null,
  status              text not null default 'open' check (status in ('open', 'cancelled')),
  is_hidden           boolean not null default false,   -- скрыт админом
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  check (
    (budget_kind = 'fixed' and budget_min is not null and budget_max is null) or
    (budget_kind = 'range' and budget_min is not null and budget_max > budget_min) or
    (budget_kind = 'offer' and budget_min is null and budget_max is null)
  )
);

create index orders_feed on public.orders (status, category_id, created_at desc);
create index orders_customer on public.orders (customer_id, created_at desc);
create index orders_target on public.orders (target_executor_id) where target_executor_id is not null;

create trigger orders_touch before update on public.orders
  for each row execute function public.touch_updated_at();

create table public.order_photos (
  id          bigserial primary key,
  order_id    bigint not null references public.orders(id) on delete cascade,
  path        text not null unique,
  sort        smallint not null default 0,
  created_at  timestamptz not null default now()
);
create index order_photos_order on public.order_photos (order_id, sort, id);

alter table public.orders       enable row level security;
alter table public.order_photos enable row level security;

create policy "read" on public.orders for select using (
  customer_id = auth.uid()
  or public.is_admin()
  or (
    status = 'open' and not is_hidden
    and exists (select 1 from public.executors e where e.id = auth.uid())
    and (not is_direct or target_executor_id = auth.uid())
    and not exists (select 1 from public.profiles p where p.id = customer_id and p.is_blocked)
  )
);
create policy "admin" on public.orders for update using (public.is_admin()) with check (public.is_admin());

-- Фото видны тем, кто видит заказ (правило выше действует и внутри этой проверки).
create policy "read" on public.order_photos for select
  using (exists (select 1 from public.orders o where o.id = order_id));
create policy "own" on public.order_photos for all
  using (exists (select 1 from public.orders o where o.id = order_id and o.customer_id = auth.uid()))
  with check (exists (select 1 from public.orders o
                      where o.id = order_id and o.customer_id = auth.uid() and o.status = 'open'));

-- Не больше 6 фото на заказ, файл только из папки <заказчик>/<заказ>/.
create function public.guard_order_photos() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  owner uuid;
begin
  -- Блокировка строки заказа: две одновременные загрузки не обойдут предел.
  select customer_id into owner from public.orders where id = new.order_id for update;
  if owner is null then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if new.path !~ ('^' || owner::text || '/' || new.order_id::text || '/[A-Za-z0-9_-]+\.jpg$') then
    raise exception 'Неверный путь к фото' using errcode = '22023';
  end if;
  if (select count(*) from public.order_photos
      where order_id = new.order_id and id is distinct from new.id) >= 6 then
    raise exception 'Не больше 6 фото' using errcode = '22023';
  end if;
  return new;
end $$;
create trigger order_photos_guard before insert or update on public.order_photos
  for each row execute function public.guard_order_photos();

-- ───────────── Хранилище фото заказов: закрытое ─────────────

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('order-photos', 'order-photos', false, 3145728, array['image/jpeg'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Номер заказа из пути <заказчик>/<заказ>/файл.jpg; null, если путь чужого вида.
create function public.order_id_from_path(path text) returns bigint
language sql immutable as $$
  select case when split_part(path, '/', 2) ~ '^[0-9]{1,18}$' then split_part(path, '/', 2)::bigint end
$$;

create function public.can_upload_order_photo(path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.orders o
                 where o.id = public.order_id_from_path(path)
                   and o.customer_id = auth.uid() and o.status = 'open')
     and (select count(*) from storage.objects
          where bucket_id = 'order-photos' and name like split_part(path, '/', 1) || '/' || split_part(path, '/', 2) || '/%') < 20
$$;
revoke execute on function public.can_upload_order_photo(text) from public, anon;
grant execute on function public.can_upload_order_photo(text) to authenticated;

create policy "order photos: read" on storage.objects for select to authenticated using (
  bucket_id = 'order-photos' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.orders o where o.id = public.order_id_from_path(name))
  )
);
create policy "order photos: upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'order-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.can_upload_order_photo(name)
);
create policy "order photos: delete" on storage.objects for delete to authenticated
  using (bucket_id = 'order-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ───────────── Функции для приложения ─────────────

create function public.order_json(o public.orders) returns jsonb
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
    'created_at', o.created_at,
    'photos', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'path', path) order by sort, id)
                        from public.order_photos where order_id = o.id), '[]'::jsonb)
  )
$$;

create function public.my_orders() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.order_json(o) order by o.created_at desc), '[]'::jsonb)
  from public.orders o
  where o.customer_id = auth.uid()
$$;

-- Создать (id нет) или поправить (id есть) свой открытый заказ.
create function public.save_order(payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  oid bigint := (payload ->> 'id')::bigint;
  kind text := payload ->> 'budget_kind';
  bmin integer := (payload ->> 'budget_min')::integer;
  bmax integer := (payload ->> 'budget_max')::integer;
  target uuid := (payload ->> 'target_executor_id')::uuid;
  descr text := btrim(coalesce(payload ->> 'description', ''));
  r public.orders;
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  if (select is_blocked from public.profiles where id = uid) then
    raise exception 'Аккаунт заблокирован' using errcode = '42501';
  end if;
  if char_length(descr) < 10 then
    raise exception 'Опишите задачу подробнее: хотя бы 10 букв' using errcode = '22023';
  end if;
  if char_length(descr) > 2000 then
    raise exception 'Описание длиннее 2000 знаков' using errcode = '22023';
  end if;
  if not exists (select 1 from public.categories
                 where id = (payload ->> 'category_id')::smallint and is_active) then
    raise exception 'Выберите категорию' using errcode = '22023';
  end if;
  if not exists (select 1 from public.districts
                 where id = (payload ->> 'district_id')::smallint and is_active) then
    raise exception 'Выберите район' using errcode = '22023';
  end if;
  if kind = 'offer' then
    bmin := null; bmax := null;
  elsif kind = 'fixed' then
    bmax := null;
    if coalesce(bmin, 0) <= 0 then
      raise exception 'Укажите бюджет' using errcode = '22023';
    end if;
  elsif kind = 'range' then
    if coalesce(bmin, 0) <= 0 or coalesce(bmax, 0) <= bmin then
      raise exception 'Бюджет «до» должен быть больше, чем «от»' using errcode = '22023';
    end if;
  else
    raise exception 'Выберите вид бюджета' using errcode = '22023';
  end if;
  if greatest(bmin, bmax) > 100000000 then
    raise exception 'Слишком большой бюджет' using errcode = '22023';
  end if;

  if oid is null then
    if target is not null and (target = uid or not exists (
        select 1 from public.executors e join public.profiles p on p.id = e.id
        where e.id = target and e.is_active and not p.is_blocked)) then
      raise exception 'Этот мастер сейчас не принимает заказы' using errcode = '22023';
    end if;
    if (select count(*) from public.orders where customer_id = uid and status = 'open') >= 10 then
      raise exception 'Открыто уже 10 заказов. Отмените ненужные, чтобы создать новый' using errcode = '22023';
    end if;
    insert into public.orders (customer_id, category_id, description, district_id, budget_kind,
                               budget_min, budget_max, is_urgent, is_direct, target_executor_id)
    values (uid, (payload ->> 'category_id')::smallint, descr, (payload ->> 'district_id')::smallint, kind,
            bmin, bmax, coalesce((payload ->> 'is_urgent')::boolean, false), target is not null, target)
    returning * into r;
    insert into public.events (user_id, name, props)
      values (uid, 'order_created', jsonb_build_object('order_id', r.id, 'category_id', r.category_id,
                                                       'direct', r.is_direct, 'urgent', r.is_urgent));
  else
    update public.orders set
      category_id = (payload ->> 'category_id')::smallint,
      description = descr,
      district_id = (payload ->> 'district_id')::smallint,
      budget_kind = kind,
      budget_min  = bmin,
      budget_max  = bmax,
      is_urgent   = coalesce((payload ->> 'is_urgent')::boolean, false)
    where id = oid and customer_id = uid and status = 'open'
    returning * into r;
    if r.id is null then
      raise exception 'Этот заказ уже нельзя изменить' using errcode = '22023';
    end if;
    insert into public.events (user_id, name, props)
      values (uid, 'order_edited', jsonb_build_object('order_id', r.id));
  end if;
  return public.order_json(r);
end $$;

create function public.cancel_order(order_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  update public.orders set status = 'cancelled'
  where id = order_id and customer_id = uid and status = 'open';
  if not found then
    raise exception 'Этот заказ уже нельзя отменить' using errcode = '22023';
  end if;
  insert into public.events (user_id, name, props)
    values (uid, 'order_cancelled', jsonb_build_object('order_id', order_id));
end $$;

revoke execute on function public.my_orders() from public, anon;
revoke execute on function public.save_order(jsonb) from public, anon;
revoke execute on function public.cancel_order(bigint) from public, anon;
grant execute on function public.my_orders() to authenticated;
grant execute on function public.save_order(jsonb) to authenticated;
grant execute on function public.cancel_order(bigint) to authenticated;
