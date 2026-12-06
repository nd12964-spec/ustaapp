// Пуш на телефон. База вызывает эту функцию на каждое новое уведомление (триггер notifications_push),
// функция отправляет его через Firebase Cloud Messaging на все телефоны человека.
//
// Секреты (Edge Functions → Secrets):
//   PUSH_HOOK_SECRET     — общий с базой секрет (в базе лежит в Vault как push_hook_secret).
//   FCM_SERVICE_ACCOUNT  — JSON служебного ключа Firebase целиком. Пока его нет, функция ничего не шлёт.
//
// Разворачивать без проверки входа (--no-verify-jwt): вызывает не человек, а база, и она подтверждает себя секретом.

import { createClient } from "npm:@supabase/supabase-js@2";

type ServiceAccount = { client_email: string; private_key: string; project_id: string };

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

/** Сравнение без утечки по времени: секрет нельзя подобрать по скорости ответа. */
function sameSecret(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function base64url(data: Uint8Array | string) {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

let cached: { token: string; until: number } | null = null;

/** Временный ключ Google для отправки (живёт час). Подписываем запрос служебным ключом Firebase. */
async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.until > now + 60) return cached.token;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const unsigned = `${base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${base64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }))}`;
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64url(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`google token ${res.status}`);
  const j = await res.json() as { access_token: string; expires_in: number };
  cached = { token: j.access_token, until: now + j.expires_in };
  return j.access_token;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply(405, { error: "method not allowed" });
  const expected = Deno.env.get("PUSH_HOOK_SECRET") ?? "";
  if (!expected || !sameSecret(req.headers.get("x-push-secret") ?? "", expected)) {
    return reply(401, { error: "unauthorized" });
  }

  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return reply(200, { skipped: "firebase is not configured" });

  let id: number;
  try {
    const body = await req.json();
    // Проверка настройки: получить разрешение Google на отправку, ничего не отправляя.
    if (body.check === true) {
      const sa = JSON.parse(raw) as ServiceAccount;
      await accessToken(sa);
      return reply(200, { ok: true, project: sa.project_id });
    }
    id = Number(body.notification_id);
  } catch (e) {
    return reply(400, { error: e instanceof SyntaxError ? "bad body or key" : `${e}`.slice(0, 200) });
  }
  if (!Number.isInteger(id)) return reply(400, { error: "bad body" });

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: n } = await admin.from("notifications")
    .select("id, user_id, kind, order_id, title, body").eq("id", id).maybeSingle();
  if (!n) return reply(200, { skipped: "no notification" });
  const { data: devices } = await admin.from("device_tokens").select("token").eq("user_id", n.user_id);
  if (!devices?.length) return reply(200, { sent: 0 });

  const sa = JSON.parse(raw) as ServiceAccount;
  const token = await accessToken(sa);
  let sent = 0;
  const dead: string[] = [];
  for (const { token: device } of devices) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: device,
          notification: { title: n.title, body: n.body },
          // Приложение по этим полям откроет нужный заказ, когда человек нажмёт на пуш.
          data: { notice_id: String(n.id), kind: n.kind, order_id: n.order_id == null ? "" : String(n.order_id) },
          android: { priority: "HIGH", notification: { sound: "default" } },
        },
      }),
    });
    if (res.ok) {
      sent++;
    } else {
      const text = await res.text();
      // Приложение удалено или токен устарел: телефон больше не наш.
      if (res.status === 404 || text.includes("UNREGISTERED") || text.includes("registration-token-not-registered")) {
        dead.push(device);
      } else {
        console.error("fcm send failed", res.status, text.slice(0, 300));
      }
    }
  }
  if (dead.length) await admin.from("device_tokens").delete().in("token", dead);
  return reply(200, { sent, removed: dead.length });
});
