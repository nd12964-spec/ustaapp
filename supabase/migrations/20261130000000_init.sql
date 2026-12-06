-- USTATAP, первая версия. Неделя 1: пользователи, исполнители, категории, каталог.
-- Заказы, отклики, чат и отзывы добавятся следующими миграциями.
--
-- Правила, которые держит эта схема:
--   * Номер телефона лежит только в auth.users (таблица входа Supabase).
--     В публичных таблицах его нет, второй стороне он откроется после выбора исполнителя.
--   * Фото паспорта и селфи хранятся в закрытом хранилище и удаляются после проверки.
--     В базе остаётся только результат: проверен, кем, когда.
--   * Категория видна в каталоге, только если в ней есть активный исполнитель.
--   * Каждое ключевое действие пишется в events.

-- ───────────── Справочники ─────────────

create table public.districts (
  id         smallserial primary key,
  name_ru    text not null unique,
  name_ky    text not null,
  sort       smallint not null default 0,
  is_active  boolean not null default true
);

create table public.category_groups (
  id       text primary key,              -- 'repair', 'build'
  name_ru  text not null,
  name_ky  text not null,
  sort     smallint not null default 0
);

create table public.categories (
  id         smallserial primary key,
  group_id   text not null references public.category_groups(id),
  name_ru    text not null unique,
  name_ky    text not null,
  icon       text not null default 'tool',  -- имя иконки в приложении (lib/icons.dart)
  sort       smallint not null default 0,
  is_active  boolean not null default true  -- false = убрана админом совсем
);

-- ───────────── Пользователи ─────────────

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  first_name  text not null default '' check (char_length(first_name) <= 60),
  last_name   text not null default '' check (char_length(last_name) <= 60),
  lang        text not null default 'ru' check (lang in ('ru', 'ky')),
  is_admin    boolean not null default false,
  is_blocked  boolean not null default false,
  consent_at  timestamptz,                  -- согласие на обработку данных при регистрации
  created_at  timestamptz not null default now()
);

-- Профиль исполнителя. Одна запись на пользователя, включается кнопкой «Предложить свои услуги».
create table public.executors (
  id                uuid primary key references public.profiles(id) on delete cascade,
  kind              text not null default 'master' check (kind in ('master', 'brigade')),
  brigade_size      smallint check (brigade_size between 2 and 100),
  about             text not null default '' check (char_length(about) <= 1000),
  experience_years  smallint check (experience_years between 0 and 70),
  is_active         boolean not null default true,   -- мастер сам может отключить профиль
  is_verified       boolean not null default false,  -- значок «Проверенный мастер»
  verified_at       timestamptz,
  verified_by       uuid references public.profiles(id),
  rating            numeric(2,1),                    -- пересчитывается из отзывов (неделя 3)
  reviews_count     integer not null default 0,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

create table public.executor_categories (
  executor_id  uuid references public.executors(id) on delete cascade,
  category_id  smallint references public.categories(id) on delete cascade,
  primary key (executor_id, category_id)
);

create table public.executor_districts (
  executor_id  uuid references public.executors(id) on delete cascade,
  district_id  smallint references public.districts(id) on delete cascade,
  primary key (executor_id, district_id)
);

-- Цены «от»: «Укладка плитки — от 700 сом/м²».
create table public.executor_prices (
  id           bigserial primary key,
  executor_id  uuid not null references public.executors(id) on delete cascade,
  title        text not null check (char_length(title) between 1 and 80),
  amount_som   integer not null check (amount_som > 0),
  unit         text not null default '' check (char_length(unit) <= 20),  -- 'м²', 'точка', ''
  sort         smallint not null default 0
);

-- Фото работ. Файл лежит в публичном хранилище work-photos, здесь только путь.
create table public.work_photos (
  id           bigserial primary key,
  executor_id  uuid not null references public.executors(id) on delete cascade,
  path         text not null,
  sort         smallint not null default 0,
  created_at   timestamptz not null default now()
);

create table public.favorites (
  user_id      uuid references public.profiles(id) on delete cascade,
  executor_id  uuid references public.executors(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (user_id, executor_id)
);

-- Заявка на проверку. Пути к фото паспорта и селфи обнуляются после решения,
-- а сами файлы удаляет серверная функция проверки.
create table public.verification_requests (
  id            bigserial primary key,
  executor_id   uuid not null references public.executors(id) on delete cascade,
  status        text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  passport_path text,
  selfie_path   text,
  reject_reason text,
  decided_by    uuid references public.profiles(id),
  decided_at    timestamptz,
  created_at    timestamptz not null default now()
);

-- Журнал событий для метрик: заказ создан, отклик, выбор, контакт, закрытие и т. д.
create table public.events (
  id          bigserial primary key,
  user_id     uuid references public.profiles(id) on delete set null,
  name        text not null,
  props       jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);

create index on public.executor_categories (category_id);
create index on public.executor_districts (district_id);
create index on public.executors (is_active, is_verified desc, rating desc nulls last);
create index on public.events (name, created_at);

-- ───────────── Автоматика ─────────────

-- Профиль создаётся сам при первом входе по номеру.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id) values (new.id) on conflict do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger executors_touch before update on public.executors
  for each row execute function public.touch_updated_at();

-- Мастер не может сам поставить себе значок или рейтинг — ни при создании, ни при правке.
-- Проверка касается только запросов из приложения (auth.uid() задан). Серверные функции
-- и SQL-редактор Supabase работают без неё.
create function public.guard_executor_fields() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.is_verified   := false;
      new.verified_at   := null;
      new.verified_by   := null;
      new.rating        := null;
      new.reviews_count := 0;
    else
      new.is_verified   := old.is_verified;
      new.verified_at   := old.verified_at;
      new.verified_by   := old.verified_by;
      new.rating        := old.rating;
      new.reviews_count := old.reviews_count;
    end if;
  end if;
  return new;
end $$;

-- То же для профиля: админ и блокировка ставятся только админом.
create function public.guard_profile_fields() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin   := old.is_admin;
    new.is_blocked := old.is_blocked;
  end if;
  return new;
end $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

create trigger executors_guard before insert or update on public.executors
  for each row execute function public.guard_executor_fields();
create trigger profiles_guard before update on public.profiles
  for each row execute function public.guard_profile_fields();

-- ───────────── Каталог ─────────────

-- Исполнитель виден в каталоге, если профиль включён и пользователь не заблокирован.
create view public.catalog_executors with (security_invoker = true) as
select e.*, p.first_name, p.last_name
from public.executors e
join public.profiles p on p.id = e.id
where e.is_active and not p.is_blocked;

-- Категории для каталога: только те, где есть хотя бы один видимый исполнитель.
-- Для создания заказа приложение читает полную таблицу categories.
create view public.catalog_categories with (security_invoker = true) as
select c.*, count(ce.id)::int as executors_count
from public.categories c
join public.executor_categories ec on ec.category_id = c.id
join public.catalog_executors ce on ce.id = ec.executor_id
where c.is_active
group by c.id;

-- ───────────── Доступ (RLS) ─────────────

alter table public.districts             enable row level security;
alter table public.category_groups       enable row level security;
alter table public.categories            enable row level security;
alter table public.profiles              enable row level security;
alter table public.executors             enable row level security;
alter table public.executor_categories   enable row level security;
alter table public.executor_districts    enable row level security;
alter table public.executor_prices       enable row level security;
alter table public.work_photos           enable row level security;
alter table public.favorites             enable row level security;
alter table public.verification_requests enable row level security;
alter table public.events                enable row level security;

-- Справочники читают все, даже без входа (каталог смотрят без регистрации). Меняет админ.
create policy "read" on public.districts       for select using (true);
create policy "read" on public.category_groups for select using (true);
create policy "read" on public.categories      for select using (true);
create policy "admin" on public.districts       for all using (public.is_admin()) with check (public.is_admin());
create policy "admin" on public.category_groups for all using (public.is_admin()) with check (public.is_admin());
create policy "admin" on public.categories      for all using (public.is_admin()) with check (public.is_admin());

-- Имя и фамилию видят все (нужно для карточки мастера и отклика). Номера здесь нет.
create policy "read" on public.profiles for select using (true);
create policy "own update" on public.profiles for update
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Исполнители и всё, что к ним относится: читают все, меняет владелец или админ.
create policy "read" on public.executors for select using (true);
create policy "own insert" on public.executors for insert with check (id = auth.uid());
create policy "own update" on public.executors for update
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

create policy "read" on public.executor_categories for select using (true);
create policy "own" on public.executor_categories for all
  using (executor_id = auth.uid()) with check (executor_id = auth.uid());
create policy "read" on public.executor_districts for select using (true);
create policy "own" on public.executor_districts for all
  using (executor_id = auth.uid()) with check (executor_id = auth.uid());
create policy "read" on public.executor_prices for select using (true);
create policy "own" on public.executor_prices for all
  using (executor_id = auth.uid()) with check (executor_id = auth.uid());
create policy "read" on public.work_photos for select using (true);
create policy "own" on public.work_photos for all
  using (executor_id = auth.uid()) with check (executor_id = auth.uid());

create policy "own" on public.favorites for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Заявку на проверку видит только сам мастер и админ.
create policy "own read" on public.verification_requests for select
  using (executor_id = auth.uid() or public.is_admin());
create policy "own insert" on public.verification_requests for insert
  with check (executor_id = auth.uid() and status = 'pending');
create policy "admin update" on public.verification_requests for update
  using (public.is_admin()) with check (public.is_admin());

-- События пишет любой вошедший пользователь от своего имени, читает только админ.
create policy "own insert" on public.events for insert with check (user_id = auth.uid());
create policy "admin read" on public.events for select using (public.is_admin());
