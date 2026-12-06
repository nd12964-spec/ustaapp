-- Время регистрации телефона — точное, а не время начала запроса:
-- иначе при нескольких регистрациях подряд «оставить 10 последних» выбирало бы случайные.
alter table public.device_tokens alter column updated_at set default clock_timestamp();

create or replace function public.register_device(token text, platform text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  insert into public.device_tokens (token, user_id, platform, updated_at)
  values (register_device.token, uid, register_device.platform, clock_timestamp())
  on conflict on constraint device_tokens_pkey do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = clock_timestamp();
  delete from public.device_tokens d
  where d.user_id = uid
    and d.token not in (select x.token from public.device_tokens x where x.user_id = uid
                        order by x.updated_at desc limit 10);
end $$;
