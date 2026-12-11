-- Разделы «Стройматериалы» и «Аренда»: магазины и пункты проката.
-- Добавляет и правит их только администратор (функции admin_*), остальные только читают активные.
-- Справочник подкатегорий совпадает с Usta/lib/shop_data.dart (проверяет test/shop_logic_test.dart).
-- Телефон магазина — рабочий номер компании, он публичный (в отличие от номеров людей в auth.users).

-- ───────────── Справочник ─────────────

create table public.shop_groups (
  id       text primary key,                                     -- 'materials', 'tools', 'machinery'
  section  text not null check (section in ('materials', 'rental')),
  name_ru  text not null,
  name_ky  text not null,
  sort     smallint not null default 0
);

create table public.shop_categories (
  id        smallint primary key,
  group_id  text not null references public.shop_groups(id),
  name_ru   text not null unique,
  name_ky   text not null,
  icon      text not null,
  sort      smallint not null default 0
);

insert into public.shop_groups (id, section, name_ru, name_ky, sort) values
  ('materials', 'materials', 'Стройматериалы', 'Курулуш материалдары', 1),
  ('tools',     'rental',    'Инструмент',     'Шаймандар',            2),
  ('machinery', 'rental',    'Техника',        'Техника',              3);

insert into public.shop_categories (id, group_id, name_ru, name_ky, icon, sort) values
  (101, 'materials', 'Цемент и сухие смеси', 'Цемент жана кургак аралашмалар', 'bag', 1),
  (102, 'materials', 'Кирпич и блоки', 'Кыш жана блоктор', 'brick', 2),
  (103, 'materials', 'Песок, щебень, ПГС', 'Кум, шагыл, ПГС', 'shovel', 3),
  (104, 'materials', 'Арматура и металлопрокат', 'Арматура жана металл прокат', 'rebar', 4),
  (105, 'materials', 'Пиломатериалы: доска, брус, OSB, фанера', 'Жыгач: такта, брус, OSB, фанера', 'beam', 5),
  (106, 'materials', 'Кровля: профнастил, шифер, металлочерепица', 'Чатыр: профнастил, шифер, металл черепица', 'roof', 6),
  (107, 'materials', 'Утеплитель и гидроизоляция', 'Жылуулоочу жана гидроизоляция', 'roll', 7),
  (108, 'materials', 'Гипсокартон и профиль', 'Гипсокартон жана профиль', 'mesh', 8),
  (109, 'materials', 'Плитка и керамогранит', 'Плитка жана керамогранит', 'tile', 9),
  (110, 'materials', 'Краски, грунтовки, обои', 'Боёктор, грунтовка, обой', 'roller', 10),
  (111, 'materials', 'Сантехника и трубы', 'Сантехника жана түтүктөр', 'pipe', 11),
  (112, 'materials', 'Электрика: кабель, розетки, автоматы', 'Электр: кабель, розетка, автомат', 'cable', 12),
  (113, 'materials', 'Двери и окна', 'Эшиктер жана терезелер', 'door', 13),
  (114, 'materials', 'Напольные покрытия: ламинат, линолеум', 'Пол жабуулары: ламинат, линолеум', 'panel', 14),
  (115, 'materials', 'Крепёж и метизы', 'Бекиткичтер жана метиздер', 'bolt', 15),
  (201, 'tools', 'Перфораторы и отбойные молотки', 'Перфораторлор жана отбойный молоттор', 'drill', 1),
  (202, 'tools', 'Болгарки и пилы', 'Болгаркалар жана араалар', 'saw', 2),
  (203, 'tools', 'Бетономешалки', 'Бетон аралаштыргычтар', 'mixer', 3),
  (204, 'tools', 'Леса и вышки-туры', 'Леса жана вышка-турлар', 'scaffold', 4),
  (205, 'tools', 'Сварочные аппараты', 'Ширетүүчү аппараттар', 'zap', 5),
  (206, 'tools', 'Генераторы и компрессоры', 'Генераторлор жана компрессорлор', 'coil', 6),
  (207, 'tools', 'Виброплиты', 'Виброплиталар', 'cube', 7),
  (208, 'tools', 'Лестницы и стремянки', 'Шаты жана тепкичтер', 'ladder', 8),
  (209, 'tools', 'Нивелиры и лазерные уровни', 'Нивелирлер жана лазердик деңгээлдер', 'level', 9),
  (221, 'machinery', 'Экскаваторы и экскаваторы-погрузчики', 'Экскаваторлор жана экскаватор-жүктөгүчтөр', 'excavator', 1),
  (222, 'machinery', 'Самосвалы', 'Самосвалдар', 'truck', 2),
  (223, 'machinery', 'Автокраны и манипуляторы', 'Автокрандар жана манипуляторлор', 'crane', 3),
  (224, 'machinery', 'Бетононасосы и миксеры', 'Бетон насостор жана миксерлер', 'mixer', 4),
  (225, 'machinery', 'Погрузчики', 'Жүктөгүчтөр', 'loader', 5),
  (226, 'machinery', 'Автовышки', 'Автомунаралар', 'lift', 6);

-- ───────────── Магазины ─────────────

create table public.shops (
  id           bigint generated always as identity primary key,
  name         text not null check (char_length(btrim(name)) between 2 and 80),
  district_id  smallint not null references public.districts(id),
  address      text not null default '' check (char_length(address) <= 200),
  lat          double precision,
  lng          double precision,
  phone        text not null check (phone ~ '^\+996[2-9][0-9]{8}$'),
  whatsapp     text not null default '' check (whatsapp = '' or whatsapp ~ '^\+996[2-9][0-9]{8}$'),
  hours        text not null default '' check (char_length(hours) <= 100),
  about        text not null default '' check (char_length(about) <= 1000),
  delivery     boolean not null default false,
  is_active    boolean not null default true,              -- false = скрыт админом, данные остаются
  created_by   uuid references auth.users(id) on delete set null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  -- Точка: обе координаты или ни одной, и только в Кыргызстане (как set_order_point).
  check ((lat is null) = (lng is null)),
  check (lat is null or (lat between 39.0 and 43.5 and lng between 69.0 and 80.5))
);

create table public.shop_category_links (
  shop_id      bigint references public.shops(id) on delete cascade,
  category_id  smallint references public.shop_categories(id),
  primary key (shop_id, category_id)
);
create index on public.shop_category_links (category_id);
create index on public.shops (district_id) where is_active;

alter table public.shop_groups          enable row level security;
alter table public.shop_categories      enable row level security;
alter table public.shops                enable row level security;
alter table public.shop_category_links  enable row level security;

-- Справочник читают все. Магазины напрямую не читаются: только через shop_list() (активные)
-- и admin_shops() (все). Писать в таблицы можно только через функции.
create policy "read" on public.shop_groups     for select using (true);
create policy "read" on public.shop_categories for select using (true);
grant select on public.shop_groups, public.shop_categories to anon, authenticated;

-- Магазин в виде, который ждёт приложение.
create function public.shop_json(s public.shops) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', s.id, 'name', s.name, 'district_id', s.district_id, 'address', s.address,
    'lat', s.lat, 'lng', s.lng, 'phone', s.phone, 'whatsapp', s.whatsapp, 'hours', s.hours,
    'about', s.about, 'delivery', s.delivery, 'is_active', s.is_active,
    'category_ids', coalesce((select jsonb_agg(l.category_id order by l.category_id)
                              from public.shop_category_links l where l.shop_id = s.id), '[]'::jsonb)
  )
$$;
revoke execute on function public.shop_json(public.shops) from public, anon, authenticated;

-- Активные магазины для разделов приложения. Открыто и без входа: это витрина.
create function public.shop_list() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(public.shop_json(s) order by s.name), '[]'::jsonb)
  from public.shops s where s.is_active
$$;
revoke execute on function public.shop_list() from public;
grant execute on function public.shop_list() to anon, authenticated;

-- ───────────── Админка ─────────────

create function public.admin_shops() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  r jsonb;
begin
  perform public.require_admin();
  select coalesce(jsonb_agg(public.shop_json(s) order by s.is_active desc, s.name), '[]'::jsonb) into r
  from public.shops s;
  return r;
end $$;

-- Создать (id нет) или изменить магазин. Возвращает его id.
-- Проверки повторяют приложение (shop_logic.dart, ShopDraft.problem), но держит их база.
create function public.admin_save_shop(payload jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  sid bigint := nullif(payload ->> 'id', '')::bigint;
  cats smallint[];
begin
  perform public.require_admin();
  select coalesce(array_agg(distinct x::smallint), '{}') into cats
  from jsonb_array_elements_text(coalesce(payload -> 'category_ids', '[]'::jsonb)) x;
  if cardinality(cats) = 0 then
    raise exception 'Выберите хотя бы одну подкатегорию' using errcode = '22023';
  end if;
  if exists (select 1 from unnest(cats) c where c not in (select id from public.shop_categories)) then
    raise exception 'Неизвестная подкатегория' using errcode = '22023';
  end if;

  if sid is null then
    insert into public.shops (name, district_id, address, lat, lng, phone, whatsapp, hours, about, delivery, created_by)
    values (btrim(payload ->> 'name'), (payload ->> 'district_id')::smallint, btrim(coalesce(payload ->> 'address', '')),
            (payload ->> 'lat')::double precision, (payload ->> 'lng')::double precision,
            payload ->> 'phone', coalesce(payload ->> 'whatsapp', ''), btrim(coalesce(payload ->> 'hours', '')),
            btrim(coalesce(payload ->> 'about', '')), coalesce((payload ->> 'delivery')::boolean, false), auth.uid())
    returning id into sid;
  else
    update public.shops set
      name = btrim(payload ->> 'name'),
      district_id = (payload ->> 'district_id')::smallint,
      address = btrim(coalesce(payload ->> 'address', '')),
      lat = (payload ->> 'lat')::double precision,
      lng = (payload ->> 'lng')::double precision,
      phone = payload ->> 'phone',
      whatsapp = coalesce(payload ->> 'whatsapp', ''),
      hours = btrim(coalesce(payload ->> 'hours', '')),
      about = btrim(coalesce(payload ->> 'about', '')),
      delivery = coalesce((payload ->> 'delivery')::boolean, false),
      updated_at = now()
    where id = sid;
    if not found then
      raise exception 'Магазин не найден' using errcode = '22023';
    end if;
  end if;

  delete from public.shop_category_links where shop_id = sid;
  insert into public.shop_category_links (shop_id, category_id) select sid, c from unnest(cats) c;

  perform public.admin_log(case when payload ? 'id' and payload ->> 'id' <> '' then 'shop_edit' else 'shop_add' end,
                           jsonb_build_object('shop_id', sid, 'name', btrim(payload ->> 'name')));
  return sid;
end $$;

-- Скрыть или вернуть магазин. Скрытый пропадает из разделов, данные остаются.
create function public.admin_set_shop_active(shop_id bigint, active boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.shops set is_active = active, updated_at = now() where id = admin_set_shop_active.shop_id;
  if not found then
    raise exception 'Магазин не найден' using errcode = '22023';
  end if;
  perform public.admin_log(case when active then 'shop_show' else 'shop_hide' end,
                           jsonb_build_object('shop_id', admin_set_shop_active.shop_id));
end $$;

-- Удалить магазин совсем (например, добавлен по ошибке).
create function public.admin_delete_shop(shop_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  n text;
begin
  perform public.require_admin();
  delete from public.shops where id = admin_delete_shop.shop_id returning name into n;
  if n is null then
    raise exception 'Магазин не найден' using errcode = '22023';
  end if;
  perform public.admin_log('shop_delete', jsonb_build_object('shop_id', admin_delete_shop.shop_id, 'name', n));
end $$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'admin_shops()', 'admin_save_shop(jsonb)', 'admin_set_shop_active(bigint, boolean)', 'admin_delete_shop(bigint)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
