-- Пуш-уведомления на телефон через Firebase. Каждое новое уведомление из таблицы notifications
-- база сама отправляет серверной функции send-push, а та — в Firebase на телефоны человека.
--
-- Адрес функции и общий секрет лежат в хранилище секретов (Vault) под именами
-- push_function_url и push_hook_secret. Пока их нет, пуши просто не отправляются.

create extension if not exists pg_net with schema extensions;

-- Телефоны, на которые слать пуш. Один человек — несколько телефонов.
create table public.device_tokens (
  token       text primary key check (char_length(token) between 10 and 4096),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  platform    text not null check (platform in ('android', 'ios')),
  updated_at  timestamptz not null default now()
);
create index device_tokens_user on public.device_tokens (user_id, updated_at desc);

-- Правил доступа нет: читать и писать можно только через функции ниже и с сервера.
alter table public.device_tokens enable row level security;

-- Запомнить телефон. Тот же телефон после входа под другим номером переходит новому владельцу.
-- Больше 10 телефонов на человека не держим: старые удаляются.
create function public.register_device(token text, platform text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Нужно войти' using errcode = '28000';
  end if;
  insert into public.device_tokens (token, user_id, platform)
  values (register_device.token, uid, register_device.platform)
  on conflict on constraint device_tokens_pkey do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
  delete from public.device_tokens d
  where d.user_id = uid
    and d.token not in (select x.token from public.device_tokens x where x.user_id = uid
                        order by x.updated_at desc limit 10);
end $$;

-- Забыть телефон при выходе из аккаунта.
create function public.unregister_device(token text) returns void
language sql security definer set search_path = '' as $$
  delete from public.device_tokens d where d.token = unregister_device.token and d.user_id = auth.uid()
$$;

revoke execute on function public.register_device(text, text) from public, anon;
revoke execute on function public.unregister_device(text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;
grant execute on function public.unregister_device(text) to authenticated;

-- Новое уведомление → запрос к send-push. Запрос уходит после записи и не задерживает её.
create function public.push_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  url text;
  secret text;
begin
  if not exists (select 1 from public.device_tokens where user_id = new.user_id) then
    return null;
  end if;
  select decrypted_secret into url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into secret from vault.decrypted_secrets where name = 'push_hook_secret';
  if url is null or secret is null then
    return null;
  end if;
  perform net.http_post(
    url := url,
    body := jsonb_build_object('notification_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    timeout_milliseconds := 10000
  );
  return null;
end $$;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.push_notification();
