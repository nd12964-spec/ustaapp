-- Точка заказа на карте: где делать работу. По желанию заказчика.
--
-- Это почти адрес, то есть личные данные. Поэтому точка лежит отдельно от заказа,
-- в таблице без политик чтения: прочитать её можно только функцией order_point —
-- автору заказа всегда, выбранному мастеру — после выбора (как номер телефона).
-- Остальные мастера видят только город. Точка удаляется вместе с заказом.

create table public.order_points (
  order_id   bigint primary key references public.orders(id) on delete cascade,
  lat        double precision not null check (lat between 39.0 and 43.5),
  lng        double precision not null check (lng between 69.0 and 80.5),
  updated_at timestamptz not null default now()
);
alter table public.order_points enable row level security;
-- Политик нет: прямой доступ закрыт всем, кроме функций ниже.

-- Поставить, сдвинуть или убрать (lat/lng = null) точку своего заказа, пока он не закрыт и не отменён.
create function public.set_order_point(order_id bigint, lat double precision, lng double precision) returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  select * into o from public.orders where id = set_order_point.order_id;
  if o.id is null or o.customer_id <> uid then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if o.status not in ('open', 'assigned') then
    raise exception 'Этот заказ уже нельзя изменить' using errcode = '22023';
  end if;
  if lat is null or lng is null then
    delete from public.order_points p where p.order_id = o.id;
    return;
  end if;
  if lat not between 39.0 and 43.5 or lng not between 69.0 and 80.5 then
    raise exception 'Точка должна быть в Кыргызстане' using errcode = '22023';
  end if;
  -- Метра точности хватает, лишние знаки не храним.
  insert into public.order_points (order_id, lat, lng)
  values (o.id, round(lat::numeric, 5)::double precision, round(lng::numeric, 5)::double precision)
  on conflict on constraint order_points_pkey do update
    set lat = excluded.lat, lng = excluded.lng, updated_at = now();
end $$;

-- Точка заказа или null. Автору — всегда, выбранному мастеру — после выбора, остальным — ошибка.
create function public.order_point(order_id bigint) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
begin
  select * into o from public.orders where id = order_point.order_id;
  if o.id is null or uid is null then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if uid <> o.customer_id
     and not (uid = o.selected_executor_id and o.status in ('assigned', 'closed')) then
    raise exception 'Точка откроется после выбора исполнителя' using errcode = '22023';
  end if;
  return (select jsonb_build_object('lat', p.lat, 'lng', p.lng)
          from public.order_points p where p.order_id = o.id);
end $$;

revoke execute on function public.set_order_point(bigint, double precision, double precision) from public, anon;
revoke execute on function public.order_point(bigint) from public, anon;
grant execute on function public.set_order_point(bigint, double precision, double precision) to authenticated;
grant execute on function public.order_point(bigint) to authenticated;
