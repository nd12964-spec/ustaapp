// Удаление аккаунта по просьбе пользователя (требование Google Play и App Store).
// Вызывается из приложения с токеном вошедшего пользователя. Удаляет его из auth.users,
// а всё связанное (профиль, анкета, избранное, заявки) база удаляет сама каскадом.
// Файлы в хранилище (фото работ, заказов, объявлений и чатов, документы на проверку) удаляются здесь же.

import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

/** Удаляет все файлы в папке пользователя. Бакета может ещё не быть — это не ошибка.
 *  А вот если файлы есть, но не удалились, аккаунт не трогаем: иначе фото останутся в сети навсегда. */
// deno-lint-ignore no-explicit-any
async function removeFolder(admin: any, bucket: string, prefix: string) {
  const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 1000 });
  if (error && bucket !== "verification") throw error;
  if (error || !data?.length) return;
  // Папки (у них нет id) обходим вглубь: фото заказов и объявлений лежат в <пользователь>/<номер>/.
  const files: string[] = [];
  for (const f of data as { name: string; id: string | null }[]) {
    if (f.id === null) await removeFolder(admin, bucket, `${prefix}/${f.name}`);
    else files.push(`${prefix}/${f.name}`);
  }
  if (files.length) {
    const { error: rmError } = await admin.storage.from(bucket).remove(files);
    if (rmError) throw rmError;
  }
  // Файлов больше 1000: удаляем следующую порцию.
  if (data.length === 1000) await removeFolder(admin, bucket, prefix);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "method not allowed" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const authHeader = req.headers.get("Authorization") ?? "";
  const asUser = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user }, error } = await asUser.auth.getUser();
  if (error || !user) return json(401, { error: "unauthorized" });

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  try {
    await removeFolder(admin, "work-photos", user.id);
    await removeFolder(admin, "order-photos", user.id);
    await removeFolder(admin, "listing-photos", user.id);
    await removeFolder(admin, "chat-photos", user.id);
    await removeFolder(admin, "verification", user.id);
  } catch (e) {
    console.error("storage cleanup failed", e);
    return json(500, { error: "storage cleanup failed" });
  }

  const { error: delError } = await admin.auth.admin.deleteUser(user.id);
  if (delError) return json(500, { error: delError.message });
  return json(200, { ok: true });
});
