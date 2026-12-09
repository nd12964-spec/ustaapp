-- Отзывы: только после закрытого заказа, одна общая оценка 1–5 и текст. Мастер может ответить.
-- На отзыв можно пожаловаться. Рейтинг и число отзывов мастера база пересчитывает сама.
-- Писать отзывы, ответы и жалобы можно только через функции ниже.

create table public.reviews (
  id           bigserial primary key,
  order_id     bigint not null unique references public.orders(id) on delete cascade,
  executor_id  uuid not null references public.executors(id) on delete cascade,
  customer_id  uuid not null references public.profiles(id) on delete cascade,
  rating       smallint not null check (rating between 1 and 5),
  text         text not null default '' check (char_length(text) <= 1000),
  reply        text check (char_length(reply) between 1 and 1000),
  replied_at   timestamptz,
  is_hidden    boolean not null default false,   -- скрыт админом по жалобе
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create index reviews_executor on public.reviews (executor_id, created_at desc);

create trigger reviews_touch before update on public.reviews
  for each row execute function public.touch_updated_at();

alter table public.reviews enable row level security;
create policy "read" on public.reviews for select using (
  not is_hidden or customer_id = auth.uid() or executor_id = auth.uid() or public.is_admin()
);
create policy "admin" on public.reviews for update using (public.is_admin()) with check (public.is_admin());

-- Жалобы на всё, что пишут люди. Пока — на отзывы; чат и заказы добавятся сюда же.
create table public.reports (
  id           bigserial primary key,
  reporter_id  uuid not null references public.profiles(id) on delete cascade,
  target_kind  text not null check (target_kind in ('review')),
  target_id    bigint not null,
  reason       text not null check (reason in ('insult', 'fake', 'personal_data', 'spam', 'other')),
  comment      text not null default '' check (char_length(comment) <= 500),
  status       text not null default 'new' check (status in ('new', 'accepted', 'rejected')),
  created_at   timestamptz not null default now(),
  unique (reporter_id, target_kind, target_id)
);
alter table public.reports enable row level security;
create policy "admin" on public.reports for all using (public.is_admin()) with check (public.is_admin());

-- ───────────── Рейтинг ─────────────

-- Средняя оценка с одним знаком и число видимых отзывов. Без отзывов — пусто.
create function public.recount_rating() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  ex uuid := coalesce(new.executor_id, old.executor_id);
begin
  update public.executors e set
    rating = (select round(avg(r.rating)::numeric, 1) from public.reviews r
              where r.executor_id = ex and not r.is_hidden),
    reviews_count = (select count(*) from public.reviews r where r.executor_id = ex and not r.is_hidden)
  where e.id = ex;
  return null;
end $$;
create trigger reviews_rating after insert or update of rating, is_hidden or delete on public.reviews
  for each row execute function public.recount_rating();

-- ───────────── Уведомления ─────────────

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('new_order', 'direct_order', 'new_response', 'selected', 'not_selected', 'close_reminder', 'new_review'));

create function public.notify_new_review() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, kind, order_id, title, body)
  values (new.executor_id, 'new_review', new.order_id,
          'Новый отзыв: ' || repeat('★', new.rating) || repeat('☆', 5 - new.rating),
          case when new.text = '' then 'Без текста. Можете ответить заказчику.' else public.snippet(new.text) end);
  return null;
end $$;
create trigger reviews_notify after insert on public.reviews
  for each row execute function public.notify_new_review();

-- ───────────── Для приложения ─────────────

-- Отзыв одним JSON. Имя автора — как везде: «Айгуль С.».
create function public.review_json(r public.reviews) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', r.id,
    'order_id', r.order_id,
    'executor_id', r.executor_id,
    'rating', r.rating,
    'text', r.text,
    'reply', r.reply,
    'replied_at', r.replied_at,
    'created_at', r.created_at,
    'is_mine', r.customer_id = auth.uid(),
    'author', coalesce((select btrim(p.first_name || ' ' ||
                          coalesce(left(nullif(btrim(p.last_name), ''), 1) || '.', ''))
                        from public.profiles p where p.id = r.customer_id), '')
  )
$$;

-- Отзывы о мастере, новые сверху. Видны всем, даже без входа.
create function public.executor_reviews(executor_id uuid) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.review_json(r) order by r.created_at desc), '[]'::jsonb)
  from (select * from public.reviews x
        where x.executor_id = executor_reviews.executor_id and not x.is_hidden
        order by x.created_at desc limit 100) r
$$;

-- Отзыв к заказу виден в самом заказе.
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
    'review', (select public.review_json(r) from public.reviews r where r.order_id = o.id),
    'photos', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'path', path) order by sort, id)
                        from public.order_photos where order_id = o.id), '[]'::jsonb)
  )
$$;

-- Оставить или поправить отзыв о выбранном мастере. Только по закрытому заказу
-- и только пока мастер не ответил: менять отзыв после ответа было бы нечестно.
create function public.leave_review(order_id bigint, rating integer, body text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o public.orders;
  t text := btrim(coalesce(leave_review.body, ''));
  r public.reviews;
begin
  select * into o from public.orders where id = leave_review.order_id;
  if o.id is null or o.customer_id is distinct from uid then
    raise exception 'Заказ не найден' using errcode = '22023';
  end if;
  if o.status <> 'closed' then
    raise exception 'Отзыв можно оставить после закрытия заказа' using errcode = '22023';
  end if;
  if o.selected_executor_id is null then
    raise exception 'Мастер удалил аккаунт' using errcode = '22023';
  end if;
  if leave_review.rating is null or leave_review.rating not between 1 and 5 then
    raise exception 'Поставьте оценку от 1 до 5' using errcode = '22023';
  end if;
  if char_length(t) > 1000 then
    raise exception 'Отзыв длиннее 1000 знаков' using errcode = '22023';
  end if;
  if exists (select 1 from public.reviews x where x.order_id = o.id and x.reply is not null) then
    raise exception 'Мастер уже ответил, отзыв изменить нельзя' using errcode = '22023';
  end if;
  insert into public.reviews (order_id, executor_id, customer_id, rating, text)
  values (o.id, o.selected_executor_id, uid, leave_review.rating, t)
  on conflict on constraint reviews_order_id_key do update set rating = excluded.rating, text = excluded.text
  returning * into r;
  insert into public.events (user_id, name, props)
    values (uid, 'review_left', jsonb_build_object('order_id', o.id, 'rating', r.rating));
  return public.review_json(r);
end $$;

-- Ответ мастера на отзыв о нём. Можно поправить.
create function public.reply_review(review_id bigint, reply text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  t text := btrim(coalesce(reply_review.reply, ''));
  r public.reviews;
begin
  if char_length(t) < 1 then
    raise exception 'Напишите ответ' using errcode = '22023';
  end if;
  if char_length(t) > 1000 then
    raise exception 'Ответ длиннее 1000 знаков' using errcode = '22023';
  end if;
  update public.reviews x set reply = t, replied_at = now()
  where x.id = reply_review.review_id and x.executor_id = auth.uid()
  returning * into r;
  if r.id is null then
    raise exception 'Отзыв не найден' using errcode = '22023';
  end if;
  return public.review_json(r);
end $$;

-- Пожаловаться на отзыв. Повторная жалоба того же человека ничего не меняет.
create function public.report_review(review_id bigint, reason text, comment text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  if not exists (select 1 from public.reviews where id = report_review.review_id) then
    raise exception 'Отзыв не найден' using errcode = '22023';
  end if;
  insert into public.reports (reporter_id, target_kind, target_id, reason, comment)
  values (uid, 'review', report_review.review_id, report_review.reason, left(btrim(coalesce(report_review.comment, '')), 500))
  on conflict on constraint reports_reporter_id_target_kind_target_id_key do nothing;
end $$;

revoke execute on function public.leave_review(bigint, integer, text) from public, anon;
revoke execute on function public.reply_review(bigint, text) from public, anon;
revoke execute on function public.report_review(bigint, text, text) from public, anon;
grant execute on function public.executor_reviews(uuid) to anon, authenticated;
grant execute on function public.leave_review(bigint, integer, text) to authenticated;
grant execute on function public.reply_review(bigint, text) to authenticated;
grant execute on function public.report_review(bigint, text, text) to authenticated;
