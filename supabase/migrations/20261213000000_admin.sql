-- Админка внутри приложения: счётчики, жалобы, блокировка, скрытие заказов, категории.
-- Каждая функция сначала проверяет, что её вызывает админ (profiles.is_admin), и пишет действие
-- в журнал events (name = 'admin_…'), чтобы было видно, кто что скрыл или заблокировал.
-- Проверка мастеров по паспорту отложена до ответа юриста (см. ТЗ: Цифровой кодекс, место хранения).

create function public.require_admin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'Нужны права администратора' using errcode = '42501';
  end if;
end $$;
revoke execute on function public.require_admin() from public, anon;
grant execute on function public.require_admin() to authenticated;

create function public.admin_log(action text, props jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.events (user_id, name, props) values (auth.uid(), 'admin_' || action, props)
$$;
revoke execute on function public.admin_log(text, jsonb) from public, anon, authenticated;

-- Имя для админки: «Айгуль С.»; пустое имя — «без имени».
create function public.short_name(uid uuid) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(nullif(btrim(p.first_name || ' ' || coalesce(left(nullif(btrim(p.last_name), ''), 1) || '.', '')), ''),
                  'без имени')
  from public.profiles p where p.id = uid
$$;
revoke execute on function public.short_name(uuid) from public, anon;
grant execute on function public.short_name(uuid) to authenticated;

-- ───────────── Сводка ─────────────

-- Главная цифра по ТЗ — закрытые заказы в неделю. И доля заказов с откликом за сутки.
create function public.admin_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  week timestamptz := now() - interval '7 days';
  r jsonb;
begin
  perform public.require_admin();
  select jsonb_build_object(
    'users', (select count(*) from public.profiles),
    'users_week', (select count(*) from public.profiles where created_at > week),
    'executors', (select count(*) from public.executors where is_active),
    'blocked', (select count(*) from public.profiles where is_blocked),
    'orders_open', (select count(*) from public.orders where status = 'open'),
    'orders_assigned', (select count(*) from public.orders where status = 'assigned'),
    'orders_closed', (select count(*) from public.orders where status = 'closed'),
    'orders_cancelled', (select count(*) from public.orders where status = 'cancelled'),
    'orders_week', (select count(*) from public.orders where created_at > week),
    'closed_week', (select count(*) from public.orders where status = 'closed' and closed_at > week),
    'responses', (select count(*) from public.responses),
    'responses_week', (select count(*) from public.responses where created_at > week),
    -- Заказы за неделю (старше суток), на которые первый отклик пришёл в течение 24 часов.
    'answered_24h', (select count(*) from public.orders o
                     where o.created_at > week and o.created_at < now() - interval '1 day'
                       and exists (select 1 from public.responses x
                                   where x.order_id = o.id and x.created_at < o.created_at + interval '1 day')),
    'orders_week_old', (select count(*) from public.orders o
                        where o.created_at > week and o.created_at < now() - interval '1 day'),
    'reviews', (select count(*) from public.reviews where not is_hidden),
    'messages_week', (select count(*) from public.messages where created_at > week),
    'reports_new', (select count(distinct (target_kind, target_id)) from public.reports where status = 'new')
  ) into r;
  return r;
end $$;

-- ───────────── Жалобы ─────────────

-- Жалобы, сгруппированные по тому, на что жалуются: текст, автор, сколько человек и почему.
create function public.admin_reports(only_new boolean default true) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  r jsonb;
begin
  perform public.require_admin();
  select coalesce(jsonb_agg(x order by (x ->> 'last_at') desc), '[]'::jsonb) into r
  from (
    select jsonb_build_object(
      'target_kind', g.target_kind,
      'target_id', g.target_id,
      'count', g.cnt,
      'reasons', g.reasons,
      'comments', g.comments,
      'status', g.status,
      'last_at', g.last_at,
      'text', case g.target_kind
                when 'review' then (select v.text from public.reviews v where v.id = g.target_id)
                when 'message' then (select m.text from public.messages m where m.id = g.target_id) end,
      'rating', (select v.rating from public.reviews v where g.target_kind = 'review' and v.id = g.target_id),
      'has_photo', (select m.photo_path is not null from public.messages m
                    where g.target_kind = 'message' and m.id = g.target_id),
      'hidden', case g.target_kind
                  when 'review' then (select v.is_hidden from public.reviews v where v.id = g.target_id)
                  when 'message' then (select m.is_hidden from public.messages m where m.id = g.target_id) end,
      'author_id', g.author,
      'author_name', public.short_name(g.author),
      'author_blocked', (select p.is_blocked from public.profiles p where p.id = g.author)
    ) x
    from (
      select rp.target_kind, rp.target_id, count(*) cnt,
             jsonb_agg(distinct rp.reason) reasons,
             coalesce(jsonb_agg(rp.comment) filter (where rp.comment <> ''), '[]'::jsonb) comments,
             case when bool_or(rp.status = 'new') then 'new'
                  when bool_or(rp.status = 'accepted') then 'accepted' else 'rejected' end status,
             max(rp.created_at) last_at,
             case rp.target_kind
               when 'review' then (select v.customer_id from public.reviews v where v.id = rp.target_id)
               when 'message' then (select m.sender_id from public.messages m where m.id = rp.target_id) end author
      from public.reports rp
      group by rp.target_kind, rp.target_id
      having not only_new or bool_or(rp.status = 'new')
      limit 200
    ) g
  ) s;
  return r;
end $$;

-- Решение по жалобе: hide — скрыть отзыв или сообщение (жалобы приняты), dismiss — оставить
-- (жалобы отклонены). block_author — заодно заблокировать автора.
create function public.admin_resolve_report(target_kind text, target_id bigint, action text,
                                            block_author boolean default false) returns void
language plpgsql security definer set search_path = '' as $$
declare
  author uuid;
begin
  perform public.require_admin();
  if action not in ('hide', 'dismiss') then
    raise exception 'Неизвестное действие' using errcode = '22023';
  end if;
  if admin_resolve_report.target_kind = 'review' then
    select v.customer_id into author from public.reviews v where v.id = admin_resolve_report.target_id;
    update public.reviews v set is_hidden = (action = 'hide') where v.id = admin_resolve_report.target_id;
  elsif admin_resolve_report.target_kind = 'message' then
    select m.sender_id into author from public.messages m where m.id = admin_resolve_report.target_id;
    update public.messages m set is_hidden = (action = 'hide') where m.id = admin_resolve_report.target_id;
  else
    raise exception 'Неизвестный тип жалобы' using errcode = '22023';
  end if;
  update public.reports rp set status = case when action = 'hide' then 'accepted' else 'rejected' end
  where rp.target_kind = admin_resolve_report.target_kind and rp.target_id = admin_resolve_report.target_id;
  if block_author and author is not null then
    perform public.admin_set_blocked(author, true);
  end if;
  perform public.admin_log('report_' || action, jsonb_build_object(
    'target_kind', admin_resolve_report.target_kind, 'target_id', admin_resolve_report.target_id,
    'blocked', block_author));
end $$;

-- ───────────── Люди ─────────────

-- Поиск по имени или номеру (можно часть номера). Пустой запрос — последние зарегистрированные.
create function public.admin_users(query text default '') returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  q text := btrim(coalesce(query, ''));
  digits text := regexp_replace(q, '\D', '', 'g');
  r jsonb;
begin
  perform public.require_admin();
  select coalesce(jsonb_agg(x order by (x ->> 'created_at') desc), '[]'::jsonb) into r
  from (
    select jsonb_build_object(
      'id', p.id,
      'name', public.short_name(p.id),
      'phone', u.phone,
      'is_blocked', p.is_blocked,
      'is_admin', p.is_admin,
      'is_executor', exists (select 1 from public.executors e where e.id = p.id),
      'orders', (select count(*) from public.orders o where o.customer_id = p.id),
      'reports', (select count(*) from public.reports rp
                  where (rp.target_kind = 'review' and rp.target_id in (select v.id from public.reviews v where v.customer_id = p.id))
                     or (rp.target_kind = 'message' and rp.target_id in (select m.id from public.messages m where m.sender_id = p.id))),
      'created_at', p.created_at
    ) x
    from public.profiles p
    join auth.users u on u.id = p.id
    where q = ''
       or (p.first_name || ' ' || p.last_name) ilike '%' || q || '%'
       or (digits <> '' and u.phone like '%' || digits || '%')
    order by p.created_at desc
    limit 50
  ) s;
  return r;
end $$;

-- Заблокировать или разблокировать. Заблокированный пропадает из каталога, его заказы скрыты,
-- он не может откликаться, создавать заказы и писать в чат. Админа и себя заблокировать нельзя.
create function public.admin_set_blocked(user_id uuid, blocked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  if admin_set_blocked.user_id = auth.uid() then
    raise exception 'Себя заблокировать нельзя' using errcode = '22023';
  end if;
  if blocked and (select is_admin from public.profiles where id = admin_set_blocked.user_id) then
    raise exception 'Администратора заблокировать нельзя' using errcode = '22023';
  end if;
  update public.profiles set is_blocked = blocked where id = admin_set_blocked.user_id;
  if not found then
    raise exception 'Человек не найден' using errcode = '22023';
  end if;
  perform public.admin_log(case when blocked then 'block' else 'unblock' end,
                           jsonb_build_object('user_id', admin_set_blocked.user_id));
end $$;

-- ───────────── Заказы ─────────────

create function public.admin_orders(only_hidden boolean default false) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  r jsonb;
begin
  perform public.require_admin();
  select coalesce(jsonb_agg(public.order_json(o) || jsonb_build_object(
           'is_hidden', o.is_hidden, 'customer_name', public.short_name(o.customer_id))
         order by o.created_at desc), '[]'::jsonb) into r
  from (select * from public.orders x where not only_hidden or x.is_hidden
        order by x.created_at desc limit 100) o;
  return r;
end $$;

create function public.admin_set_order_hidden(order_id bigint, hidden boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.orders set is_hidden = hidden where id = admin_set_order_hidden.order_id;
  if not found then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  perform public.admin_log(case when hidden then 'hide_order' else 'show_order' end,
                           jsonb_build_object('order_id', admin_set_order_hidden.order_id));
end $$;

-- ───────────── Категории ─────────────

create function public.admin_categories() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  r jsonb;
begin
  perform public.require_admin();
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', c.id, 'group_id', c.group_id, 'name_ru', c.name_ru, 'icon', c.icon, 'is_active', c.is_active,
    'executors', (select count(*) from public.executor_categories ec
                  join public.executors e on e.id = ec.executor_id
                  where ec.category_id = c.id and e.is_active),
    'orders', (select count(*) from public.orders o where o.category_id = c.id)
  ) order by c.sort, c.id), '[]'::jsonb) into r
  from public.categories c;
  return r;
end $$;

-- Выключенная категория пропадает из выбора в заказах, анкетах и каталоге. Данные не удаляются.
create function public.admin_set_category_active(category_id integer, active boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.categories set is_active = active where id = admin_set_category_active.category_id;
  if not found then
    raise exception 'Категория не найдена' using errcode = '22023';
  end if;
  perform public.admin_log(case when active then 'category_on' else 'category_off' end,
                           jsonb_build_object('category_id', admin_set_category_active.category_id));
end $$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'admin_stats()', 'admin_reports(boolean)', 'admin_resolve_report(text, bigint, text, boolean)',
    'admin_users(text)', 'admin_set_blocked(uuid, boolean)', 'admin_orders(boolean)',
    'admin_set_order_hidden(bigint, boolean)', 'admin_categories()', 'admin_set_category_active(integer, boolean)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
