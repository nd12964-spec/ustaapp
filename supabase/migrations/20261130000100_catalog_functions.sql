-- Функции, которые вызывает приложение: список каталога, свой профиль мастера, сохранение профиля.
-- Все работают с правами вызывающего (security invoker), поэтому правила доступа (RLS) действуют.

-- Исполнитель одним JSON: профиль, категории, районы, цены, число фото.
create function public.executor_json(e public.executors, p public.profiles) returns jsonb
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
    'photo_count', (select count(*) from public.work_photos where executor_id = e.id)
  )
$$;

-- Каталог: все видимые исполнители. При 20–200 мастерах проще отдать всех и фильтровать
-- на телефоне; когда мастеров станет тысячи, фильтры переедут сюда.
create function public.catalog_list() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.executor_json(e, p)), '[]'::jsonb)
  from public.executors e
  join public.profiles p on p.id = e.id
  where e.is_active and not p.is_blocked
$$;

-- Свой профиль мастера, даже отключённый. null, если ещё не создан.
create function public.my_executor() returns jsonb
language sql stable as $$
  select public.executor_json(e, p)
  from public.executors e
  join public.profiles p on p.id = e.id
  where e.id = auth.uid()
$$;

-- Сохранить свой профиль мастера целиком, одной операцией: либо всё, либо ничего.
create function public.save_my_executor(payload jsonb) returns jsonb
language plpgsql as $$
declare
  uid uuid := auth.uid();
  cats smallint[];
  dists smallint[];
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;

  cats  := array(select distinct (jsonb_array_elements_text(payload -> 'category_ids'))::smallint);
  dists := array(select distinct (jsonb_array_elements_text(payload -> 'district_ids'))::smallint);
  if cardinality(cats) = 0 then
    raise exception 'Выберите хотя бы одну специальность' using errcode = '22023';
  end if;
  if cardinality(dists) = 0 then
    raise exception 'Выберите хотя бы один район' using errcode = '22023';
  end if;
  if jsonb_array_length(coalesce(payload -> 'prices', '[]'::jsonb)) > 10 then
    raise exception 'Не больше 10 цен' using errcode = '22023';
  end if;

  insert into public.executors (id, kind, brigade_size, about, experience_years, is_active)
  values (
    uid,
    payload ->> 'kind',
    case when payload ->> 'kind' = 'brigade' then (payload ->> 'brigade_size')::smallint end,
    coalesce(payload ->> 'about', ''),
    (payload ->> 'experience_years')::smallint,
    coalesce((payload ->> 'is_active')::boolean, true)
  )
  on conflict (id) do update set
    kind             = excluded.kind,
    brigade_size     = excluded.brigade_size,
    about            = excluded.about,
    experience_years = excluded.experience_years,
    is_active        = excluded.is_active;

  delete from public.executor_categories where executor_id = uid;
  insert into public.executor_categories (executor_id, category_id)
    select uid, c from unnest(cats) c;

  delete from public.executor_districts where executor_id = uid;
  insert into public.executor_districts (executor_id, district_id)
    select uid, d from unnest(dists) d;

  delete from public.executor_prices where executor_id = uid;
  insert into public.executor_prices (executor_id, title, amount_som, unit, sort)
    select uid, x ->> 'title', (x ->> 'amount_som')::integer, coalesce(x ->> 'unit', ''), (n - 1)::smallint
    from jsonb_array_elements(coalesce(payload -> 'prices', '[]'::jsonb)) with ordinality as t(x, n);

  insert into public.events (user_id, name, props)
    values (uid, 'executor_saved', jsonb_build_object('categories', cats, 'active', payload -> 'is_active'));

  return public.my_executor();
end $$;

-- Включить или выключить свой профиль в каталоге.
create function public.set_my_executor_active(active boolean) returns void
language sql as $$
  update public.executors set is_active = active where id = auth.uid()
$$;

-- По умолчанию в Postgres функцию может вызвать кто угодно. Сохранение — только вошедшим.
revoke execute on function public.my_executor() from public, anon;
revoke execute on function public.save_my_executor(jsonb) from public, anon;
revoke execute on function public.set_my_executor_active(boolean) from public, anon;
grant execute on function public.catalog_list() to anon, authenticated;
grant execute on function public.my_executor() to authenticated;
grant execute on function public.save_my_executor(jsonb) to authenticated;
grant execute on function public.set_my_executor_active(boolean) to authenticated;
