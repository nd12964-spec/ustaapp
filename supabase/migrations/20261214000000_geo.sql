-- Вся страна: области → города. Раньше справочник districts был районами Бишкека,
-- теперь это населённые пункты: 34 города (Бишкек и Ош — отдельно от областей) и по одному
-- «селу» на каждую область для заказов вне городов. Координаты — OpenStreetMap (Nominatim), 08.12.2026.
--
-- Где работает мастер: вся страна, целые области и/или отдельные города.
-- Заказ всегда в одном населённом пункте. Уведомление о заказе получают только мастера,
-- чья зона его покрывает.

create table public.regions (
  id       smallint primary key,
  name_ru  text not null unique,
  name_ky  text not null,
  -- Город республиканского значения (Бишкек, Ош): регион из одного города.
  is_city  boolean not null default false,
  sort     smallint not null default 0
);
alter table public.regions enable row level security;
create policy "read" on public.regions for select using (true);
create policy "admin" on public.regions for all using (public.is_admin()) with check (public.is_admin());

insert into public.regions (id, name_ru, name_ky, is_city, sort) values
  (1, 'Бишкек', 'Бишкек', true, 1),
  (2, 'Ош', 'Ош', true, 2),
  (3, 'Чуйская область', 'Чүй облусу', false, 3),
  (4, 'Иссык-Кульская область', 'Ысык-Көл облусу', false, 4),
  (5, 'Нарынская область', 'Нарын облусу', false, 5),
  (6, 'Таласская область', 'Талас облусу', false, 6),
  (7, 'Джалал-Абадская область', 'Жалал-Абад облусу', false, 7),
  (8, 'Ошская область', 'Ош облусу', false, 8),
  (9, 'Баткенская область', 'Баткен облусу', false, 9);

alter table public.districts
  add column region_id smallint references public.regions(id),
  add column lat double precision,
  add column lng double precision,
  -- false — «село области»: всё, что не город.
  add column is_city boolean not null default true;

-- Районы Бишкека сливаются в один город Бишкек (id 1). Живых заказов на 08.12.2026 нет,
-- у мастеров районы заменяются Бишкеком.
update public.orders set district_id = 1 where district_id between 2 and 14;
insert into public.executor_districts (executor_id, district_id)
  select distinct executor_id, 1::smallint from public.executor_districts where district_id between 2 and 14
  on conflict do nothing;
delete from public.executor_districts where district_id between 2 and 14;
delete from public.districts where id between 2 and 14;
update public.districts
  set name_ru = 'Бишкек', name_ky = 'Бишкек', region_id = 1, lat = 42.8761, lng = 74.6037, is_city = true, sort = 1
  where id = 1;

insert into public.districts (id, name_ru, name_ky, region_id, lat, lng, is_city, sort) values
  (15, 'Ош', 'Ош', 2, 40.5173, 72.805, true, 2),
  (16, 'Токмок', 'Токмок', 3, 42.8377, 75.2952, true, 3),
  (17, 'Кара-Балта', 'Кара-Балта', 3, 42.8011, 73.8523, true, 4),
  (18, 'Кант', 'Кант', 3, 42.8918, 74.8546, true, 5),
  (19, 'Шопоков', 'Шопоков', 3, 42.8575, 74.342, true, 6),
  (20, 'Каинды', 'Кайыңды', 3, 42.8271, 73.6784, true, 7),
  (21, 'Кемин', 'Кемин', 3, 42.7821, 75.6895, true, 8),
  (22, 'Орловка', 'Орловка', 3, 42.7427, 75.5888, true, 9),
  (23, 'Каракол', 'Каракол', 4, 42.4917, 78.3969, true, 10),
  (24, 'Балыкчы', 'Балыкчы', 4, 42.4571, 76.1962, true, 11),
  (25, 'Чолпон-Ата', 'Чолпон-Ата', 4, 42.6417, 77.0665, true, 12),
  (26, 'Нарын', 'Нарын', 5, 41.4286, 75.9976, true, 13),
  (27, 'Талас', 'Талас', 6, 42.522, 72.2477, true, 14),
  (28, 'Джалал-Абад (Манас)', 'Жалал-Абад (Манас)', 7, 40.9298, 73.0012, true, 15),
  (29, 'Базар-Коргон', 'Базар-Коргон', 7, 41.0349, 72.7429, true, 16),
  (30, 'Кербен', 'Кербен', 7, 41.4896, 71.7546, true, 17),
  (31, 'Токтогул', 'Токтогул', 7, 41.8719, 72.9378, true, 18),
  (32, 'Кара-Куль', 'Кара-Көл', 7, 41.6316, 72.6717, true, 19),
  (33, 'Майлуу-Суу', 'Майлуу-Суу', 7, 41.2457, 72.4508, true, 20),
  (34, 'Таш-Кумыр', 'Таш-Көмүр', 7, 41.3453, 72.2215, true, 21),
  (35, 'Кочкор-Ата', 'Кочкор-Ата', 7, 41.0354, 72.4834, true, 22),
  (36, 'Кок-Жангак', 'Көк-Жаңгак', 7, 41.0309, 73.1978, true, 23),
  (37, 'Шамалды-Сай', 'Шамалды-Сай', 7, 41.1987, 72.1802, true, 24),
  (38, 'Узген', 'Өзгөн', 8, 40.7688, 73.2987, true, 25),
  (39, 'Кара-Суу', 'Кара-Суу', 8, 40.7069, 72.8799, true, 26),
  (40, 'Ноокат', 'Ноокат', 8, 40.2657, 72.6178, true, 27),
  (41, 'Гульча', 'Гүлчө', 8, 40.3216, 73.431, true, 28),
  (42, 'Баткен', 'Баткен', 9, 40.0612, 70.8201, true, 29),
  (43, 'Кызыл-Кия', 'Кызыл-Кыя', 9, 40.26, 72.1312, true, 30),
  (44, 'Раззаков', 'Раззаков', 9, 39.8361, 69.5312, true, 31),
  (45, 'Сулюкта', 'Сүлүктү', 9, 39.9407, 69.5712, true, 32),
  (46, 'Кадамжай', 'Кадамжай', 9, 40.1302, 71.7288, true, 33),
  (47, 'Айдаркен', 'Айдаркен', 9, 39.9464, 71.3424, true, 34),
  (48, 'Чуйская обл., село', 'Чүй облусу, айыл', 3, null, null, false, 35),
  (49, 'Иссык-Кульская обл., село', 'Ысык-Көл облусу, айыл', 4, null, null, false, 36),
  (50, 'Нарынская обл., село', 'Нарын облусу, айыл', 5, null, null, false, 37),
  (51, 'Таласская обл., село', 'Талас облусу, айыл', 6, null, null, false, 38),
  (52, 'Джалал-Абадская обл., село', 'Жалал-Абад облусу, айыл', 7, null, null, false, 39),
  (53, 'Ошская обл., село', 'Ош облусу, айыл', 8, null, null, false, 40),
  (54, 'Баткенская обл., село', 'Баткен облусу, айыл', 9, null, null, false, 41);
select setval('public.districts_id_seq', 54);

alter table public.districts alter column region_id set not null;
create index on public.districts (region_id);

-- ───────────── Зона мастера ─────────────

alter table public.executors add column covers_country boolean not null default false;

create table public.executor_regions (
  executor_id uuid references public.executors(id) on delete cascade,
  region_id   smallint references public.regions(id) on delete cascade,
  primary key (executor_id, region_id)
);
create index on public.executor_regions (region_id);
alter table public.executor_regions enable row level security;
create policy "read" on public.executor_regions for select using (true);

-- Покрывает ли зона мастера населённый пункт.
create function public.executor_covers(executor uuid, place smallint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.executors where id = executor and covers_country)
      or exists (select 1 from public.executor_districts where executor_id = executor and district_id = place)
      or exists (select 1 from public.executor_regions er join public.districts d on d.region_id = er.region_id
                 where er.executor_id = executor and d.id = place)
$$;

create or replace function public.executor_json(e public.executors, p public.profiles) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'id', e.id,
    'first_name', p.first_name,
    'last_name', p.last_name,
    'kind', e.kind,
    'brigade_size', e.brigade_size,
    'about', e.about,
    'experience_years', e.experience_years,
    'is_active', e.is_active,
    'is_verified', e.is_verified,
    'rating', e.rating,
    'reviews_count', e.reviews_count,
    'category_ids', coalesce((select jsonb_agg(category_id order by category_id)
                              from public.executor_categories where executor_id = e.id), '[]'::jsonb),
    'covers_country', e.covers_country,
    'region_ids', coalesce((select jsonb_agg(region_id order by region_id)
                            from public.executor_regions where executor_id = e.id), '[]'::jsonb),
    'district_ids', coalesce((select jsonb_agg(district_id order by district_id)
                              from public.executor_districts where executor_id = e.id), '[]'::jsonb),
    'prices', coalesce((select jsonb_agg(jsonb_build_object('title', title, 'amount_som', amount_som, 'unit', unit)
                                         order by sort, id)
                        from public.executor_prices where executor_id = e.id), '[]'::jsonb),
    'photo_count', (select count(*) from public.work_photos where executor_id = e.id),
    'photos', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'path', path) order by sort, id)
                        from public.work_photos where executor_id = e.id), '[]'::jsonb)
  )
$$;

-- Анкета целиком. Зона: covers_country, region_ids, district_ids (города); хотя бы что-то одно.
-- Город, который уже входит в выбранную область, не хранится отдельно.
create or replace function public.save_my_executor(payload jsonb) returns jsonb
language plpgsql as $$
declare
  uid uuid := auth.uid();
  cats smallint[];
  regs smallint[];
  dists smallint[];
  whole boolean := coalesce((payload ->> 'covers_country')::boolean, false);
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;

  cats  := array(select distinct (jsonb_array_elements_text(payload -> 'category_ids'))::smallint);
  regs  := case when whole then '{}'::smallint[]
           else array(select distinct (jsonb_array_elements_text(coalesce(payload -> 'region_ids', '[]'::jsonb)))::smallint) end;
  dists := case when whole then '{}'::smallint[]
           else array(select distinct x from (select (jsonb_array_elements_text(coalesce(payload -> 'district_ids', '[]'::jsonb)))::smallint x) s
                      where not exists (select 1 from public.districts d where d.id = s.x and d.region_id = any(regs))) end;
  if cardinality(cats) = 0 then
    raise exception 'Выберите хотя бы одну специальность' using errcode = '22023';
  end if;
  if not whole and cardinality(regs) = 0 and cardinality(dists) = 0 then
    raise exception 'Выберите, где вы работаете' using errcode = '22023';
  end if;
  if jsonb_array_length(coalesce(payload -> 'prices', '[]'::jsonb)) > 10 then
    raise exception 'Не больше 10 цен' using errcode = '22023';
  end if;

  insert into public.executors (id, kind, brigade_size, about, experience_years, is_active, covers_country)
  values (
    uid,
    payload ->> 'kind',
    case when payload ->> 'kind' = 'brigade' then (payload ->> 'brigade_size')::smallint end,
    coalesce(payload ->> 'about', ''),
    (payload ->> 'experience_years')::smallint,
    coalesce((payload ->> 'is_active')::boolean, true),
    whole
  )
  on conflict (id) do update set
    kind             = excluded.kind,
    brigade_size     = excluded.brigade_size,
    about            = excluded.about,
    experience_years = excluded.experience_years,
    is_active        = excluded.is_active,
    covers_country   = excluded.covers_country;

  delete from public.executor_categories where executor_id = uid;
  insert into public.executor_categories (executor_id, category_id)
    select uid, c from unnest(cats) c;

  delete from public.executor_regions where executor_id = uid;
  insert into public.executor_regions (executor_id, region_id)
    select uid, r from unnest(regs) r;

  delete from public.executor_districts where executor_id = uid;
  insert into public.executor_districts (executor_id, district_id)
    select uid, d from unnest(dists) d;

  delete from public.executor_prices where executor_id = uid;
  insert into public.executor_prices (executor_id, title, amount_som, unit, sort)
    select uid, x ->> 'title', (x ->> 'amount_som')::integer, coalesce(x ->> 'unit', ''), (n - 1)::smallint
    from jsonb_array_elements(coalesce(payload -> 'prices', '[]'::jsonb)) with ordinality as t(x, n);

  insert into public.events (user_id, name, props)
    values (uid, 'executor_saved', jsonb_build_object('categories', cats, 'active', payload -> 'is_active',
                                                      'country', whole, 'regions', regs, 'cities', dists));

  return public.my_executor();
end $$;

-- Новый заказ: прямой — только адресату, обычный — включённым мастерам этой категории,
-- чья зона покрывает населённый пункт заказа.
create or replace function public.notify_new_order() returns trigger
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
      and public.executor_covers(e.id, new.district_id)
    on conflict do nothing;
  end if;
  return null;
end $$;
