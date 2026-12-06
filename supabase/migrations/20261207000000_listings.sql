-- Объявления мастеров и бригад: «Установка унитаза — от 1500 сом» со своими фото.
-- У исполнителя может быть до 10 объявлений. Каждое — в одной из его специальностей.
-- Районы берутся из анкеты исполнителя. Видны все включённые объявления включённых анкет
-- незаблокированных людей. Менять объявление можно только через функции ниже.

create table public.listings (
  id           bigserial primary key,
  executor_id  uuid not null references public.executors(id) on delete cascade,
  category_id  smallint not null references public.categories(id),
  title        text not null check (char_length(title) between 5 and 80),
  description  text not null default '' check (char_length(description) <= 1000),
  price_from   integer check (price_from between 1 and 100000000),   -- null: «цена договорная»
  unit         text not null default '' check (char_length(unit) <= 20),
  is_active    boolean not null default true,     -- мастер сам может скрыть
  is_hidden    boolean not null default false,    -- скрыто админом
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index listings_executor on public.listings (executor_id, created_at);
create index listings_feed on public.listings (category_id) where is_active and not is_hidden;

create trigger listings_touch before update on public.listings
  for each row execute function public.touch_updated_at();

create table public.listing_photos (
  id          bigserial primary key,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  path        text not null unique,
  sort        smallint not null default 0,
  created_at  timestamptz not null default now()
);
create index listing_photos_listing on public.listing_photos (listing_id, sort, id);

alter table public.listings       enable row level security;
alter table public.listing_photos enable row level security;

create policy "read" on public.listings for select using (
  executor_id = auth.uid()
  or public.is_admin()
  or (is_active and not is_hidden)
);
create policy "admin" on public.listings for update using (public.is_admin()) with check (public.is_admin());

create policy "read" on public.listing_photos for select using (true);
create policy "own" on public.listing_photos for all
  using (exists (select 1 from public.listings l where l.id = listing_id and l.executor_id = auth.uid()))
  with check (exists (select 1 from public.listings l where l.id = listing_id and l.executor_id = auth.uid()));

-- Не больше 6 фото на объявление, файл только из папки <мастер>/<объявление>/.
create function public.guard_listing_photos() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  owner uuid;
begin
  -- Блокировка строки объявления: две одновременные загрузки не обойдут предел.
  select executor_id into owner from public.listings where id = new.listing_id for update;
  if owner is null then
    raise exception 'Объявление не найдено' using errcode = '22023';
  end if;
  if new.path !~ ('^' || owner::text || '/' || new.listing_id::text || '/[A-Za-z0-9_-]+\.jpg$') then
    raise exception 'Неверный путь к фото' using errcode = '22023';
  end if;
  if (select count(*) from public.listing_photos
      where listing_id = new.listing_id and id is distinct from new.id) >= 6 then
    raise exception 'Не больше 6 фото' using errcode = '22023';
  end if;
  return new;
end $$;
create trigger listing_photos_guard before insert or update on public.listing_photos
  for each row execute function public.guard_listing_photos();

-- ───────────── Хранилище фото объявлений: публичное, как фото работ ─────────────

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listing-photos', 'listing-photos', true, 3145728, array['image/jpeg'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Номер объявления из пути <мастер>/<объявление>/файл.jpg; null, если путь чужого вида.
create function public.listing_id_from_path(path text) returns bigint
language sql immutable as $$
  select case when split_part(path, '/', 2) ~ '^[0-9]{1,18}$' then split_part(path, '/', 2)::bigint end
$$;

-- Загрузить можно только в своё объявление и не больше 20 файлов на объявление
-- (6 фото по две копии плюс запас на оборвавшиеся загрузки).
create function public.can_upload_listing_photo(path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.listings l
                 where l.id = public.listing_id_from_path(path) and l.executor_id = auth.uid())
     and (select count(*) from storage.objects
          where bucket_id = 'listing-photos'
            and name like split_part(path, '/', 1) || '/' || split_part(path, '/', 2) || '/%') < 20
$$;
revoke execute on function public.can_upload_listing_photo(text) from public, anon;
grant execute on function public.can_upload_listing_photo(text) to authenticated;

create policy "listing photos: own read" on storage.objects for select to authenticated
  using (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "listing photos: upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'listing-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.can_upload_listing_photo(name)
);
create policy "listing photos: delete" on storage.objects for delete to authenticated
  using (bucket_id = 'listing-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ───────────── Функции для приложения ─────────────

create function public.listing_json(l public.listings) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'id', l.id,
    'executor_id', l.executor_id,
    'category_id', l.category_id,
    'title', l.title,
    'description', l.description,
    'price_from', l.price_from,
    'unit', l.unit,
    'is_active', l.is_active,
    'created_at', l.created_at,
    'updated_at', l.updated_at,
    'photos', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'path', path) order by sort, id)
                        from public.listing_photos where listing_id = l.id), '[]'::jsonb)
  )
$$;

-- Все видимые объявления. Как и каталог мастеров, фильтруются на телефоне,
-- пока их сотни; при тысячах поиск переедет сюда.
create function public.listings_list() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.listing_json(l)), '[]'::jsonb)
  from public.listings l
  join public.executors e on e.id = l.executor_id
  join public.profiles p on p.id = e.id
  where l.is_active and not l.is_hidden and e.is_active and not p.is_blocked
    -- Мастер убрал специальность из анкеты: объявления по ней прячутся, пока он её не вернёт.
    and exists (select 1 from public.executor_categories ec
                where ec.executor_id = e.id and ec.category_id = l.category_id)
$$;

create function public.my_listings() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.listing_json(l) order by l.created_at), '[]'::jsonb)
  from public.listings l
  where l.executor_id = auth.uid()
$$;

-- Создать (id нет) или поправить (id есть) своё объявление.
create function public.save_listing(payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  lid bigint := (payload ->> 'id')::bigint;
  cat smallint := (payload ->> 'category_id')::smallint;
  ttl text := btrim(coalesce(payload ->> 'title', ''));
  descr text := btrim(coalesce(payload ->> 'description', ''));
  price integer := (payload ->> 'price_from')::integer;
  u text := btrim(coalesce(payload ->> 'unit', ''));
  r public.listings;
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  if (select is_blocked from public.profiles where id = uid) then
    raise exception 'Аккаунт заблокирован' using errcode = '42501';
  end if;
  if not exists (select 1 from public.executors where id = uid) then
    raise exception 'Сначала заполните анкету мастера' using errcode = '22023';
  end if;
  if not exists (select 1 from public.executor_categories ec
                 join public.categories c on c.id = ec.category_id
                 where ec.executor_id = uid and ec.category_id = cat and c.is_active) then
    raise exception 'Выберите одну из своих специальностей' using errcode = '22023';
  end if;
  if char_length(ttl) < 5 then
    raise exception 'Название слишком короткое: хотя бы 5 букв' using errcode = '22023';
  end if;
  if char_length(ttl) > 80 then
    raise exception 'Название длиннее 80 знаков' using errcode = '22023';
  end if;
  if char_length(descr) > 1000 then
    raise exception 'Описание длиннее 1000 знаков' using errcode = '22023';
  end if;
  if price is not null and (price <= 0 or price > 100000000) then
    raise exception 'Проверьте цену' using errcode = '22023';
  end if;
  if price is null then
    u := '';
  end if;
  if char_length(u) > 20 then
    raise exception 'Проверьте единицу цены' using errcode = '22023';
  end if;

  if lid is null then
    -- Блокировка анкеты: два одновременных сохранения не обойдут предел.
    perform 1 from public.executors where id = uid for update;
    if (select count(*) from public.listings where executor_id = uid) >= 10 then
      raise exception 'Не больше 10 объявлений. Удалите ненужное, чтобы добавить новое' using errcode = '22023';
    end if;
    insert into public.listings (executor_id, category_id, title, description, price_from, unit, is_active)
    values (uid, cat, ttl, descr, price, u, coalesce((payload ->> 'is_active')::boolean, true))
    returning * into r;
    insert into public.events (user_id, name, props)
      values (uid, 'listing_created', jsonb_build_object('listing_id', r.id, 'category_id', r.category_id));
  else
    update public.listings set
      category_id = cat,
      title       = ttl,
      description = descr,
      price_from  = price,
      unit        = u,
      is_active   = coalesce((payload ->> 'is_active')::boolean, true)
    where id = lid and executor_id = uid
    returning * into r;
    if r.id is null then
      raise exception 'Объявление не найдено' using errcode = '22023';
    end if;
  end if;
  return public.listing_json(r);
end $$;

-- Удалить своё объявление. Файлы фото приложение удаляет само, до этого вызова.
create function public.delete_listing(listing_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.listings where id = listing_id and executor_id = auth.uid();
  if not found then
    raise exception 'Объявление не найдено' using errcode = '22023';
  end if;
end $$;

revoke execute on function public.my_listings() from public, anon;
revoke execute on function public.save_listing(jsonb) from public, anon;
revoke execute on function public.delete_listing(bigint) from public, anon;
grant execute on function public.listings_list() to anon, authenticated;
grant execute on function public.my_listings() to authenticated;
grant execute on function public.save_listing(jsonb) to authenticated;
grant execute on function public.delete_listing(bigint) to authenticated;
