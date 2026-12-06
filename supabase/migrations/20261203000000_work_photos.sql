-- Фото работ мастера: хранилище, правила доступа и выдача в каталог.
-- Файл лежит по пути <id мастера>/<случайное имя>.jpg. Смотреть может любой, менять только владелец.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('work-photos', 'work-photos', true, 3145728, array['image/jpeg'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Можно ли вошедшему загрузить ещё один файл. Нужна анкета мастера и место:
-- запас сверх 10 фото оставлен на загрузки, которые оборвались на полпути.
create function public.can_upload_work_photo() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.executors where id = auth.uid())
     and (select count(*) from storage.objects
          where bucket_id = 'work-photos' and name like auth.uid()::text || '/%') < 30
$$;
revoke execute on function public.can_upload_work_photo() from public, anon;
grant execute on function public.can_upload_work_photo() to authenticated;

create policy "work photos: own read" on storage.objects for select to authenticated
  using (bucket_id = 'work-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "work photos: own upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'work-photos'
              and (storage.foldername(name))[1] = auth.uid()::text
              and public.can_upload_work_photo());
create policy "work photos: own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'work-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- Не больше 10 фото, и ссылаться можно только на файл из своей папки.
create function public.guard_work_photos() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.path !~ ('^' || new.executor_id::text || '/[A-Za-z0-9_-]+\.jpg$') then
    raise exception 'Неверный путь к фото' using errcode = '22023';
  end if;
  -- Блокировка строки мастера: две одновременные загрузки не обойдут предел.
  perform 1 from public.executors where id = new.executor_id for update;
  if (select count(*) from public.work_photos
      where executor_id = new.executor_id and id is distinct from new.id) >= 10 then
    raise exception 'Не больше 10 фото' using errcode = '22023';
  end if;
  return new;
end $$;

create trigger work_photos_guard before insert or update on public.work_photos
  for each row execute function public.guard_work_photos();
create unique index work_photos_path on public.work_photos (path);
create index work_photos_executor on public.work_photos (executor_id, sort, id);

-- То же, что раньше, плюс список фото.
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
