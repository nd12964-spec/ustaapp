-- Защита полей мастера (значок, рейтинг) срабатывала на любой запрос вошедшего человека,
-- в том числе когда база сама пересчитывает рейтинг после отзыва заказчика. Теперь она смотрит,
-- от чьего имени идёт запись: прямые запросы приложения (роли anon и authenticated) не могут
-- менять эти поля, а серверные функции и триггеры (владелец базы) — могут.
create or replace function public.guard_executor_fields() returns trigger
language plpgsql as $$
begin
  if current_user in ('anon', 'authenticated') and not public.is_admin() then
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
