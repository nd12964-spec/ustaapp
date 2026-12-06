// Доставка кода входа. Supabase вызывает эту функцию вместо отправки SMS
// (Authentication → Hooks → Send SMS hook) и передаёт номер и код.
//
// Порядок: Telegram (Telegram Gateway, ~$0.01 за доставленный код) → SMS, если Telegram нет.
//
// Секреты (Edge Functions → Secrets):
//   SEND_SMS_HOOK_SECRET  — из настроек хука, вид "v1,whsec_..."
//   TELEGRAM_GATEWAY_TOKEN — токен из gateway.telegram.org
//   SMS_* — пока не заданы: SMS-провайдер ещё не выбран (см. supabase/README.md).

import { Webhook } from "npm:standardwebhooks@1.0.0";

const GATEWAY = "https://gatewayapi.telegram.org";
const CODE_TTL_SECONDS = 300;

type HookPayload = { user: { phone?: string }; sms: { otp: string } };

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

function hookError(status: number, message: string) {
  return reply(status, { error: { http_code: status, message } });
}

/** Supabase хранит номер без плюса. Telegram ждёт формат E.164: +996XXXXXXXXX. */
function toE164(phone: string): string {
  const digits = phone.replace(/\D/g, "");
  return `+${digits}`;
}

async function gateway(method: string, params: Record<string, unknown>) {
  const token = Deno.env.get("TELEGRAM_GATEWAY_TOKEN");
  if (!token) return { ok: false, error: "NO_TOKEN" };
  const res = await fetch(`${GATEWAY}/${method}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify(params),
  });
  return await res.json() as { ok: boolean; result?: { request_id: string }; error?: string };
}

/** true — код ушёл в Telegram. false — у человека нет Telegram или Gateway недоступен. */
async function sendTelegram(phone: string, code: string): Promise<boolean> {
  try {
    // Проверка бесплатна, если отправить нельзя. Если можно — оплата одна на request_id,
    // а сама отправка с этим request_id уже ничего не стоит.
    const check = await gateway("checkSendAbility", { phone_number: phone });
    if (!check.ok || !check.result) {
      console.log(`telegram: cannot send (${check.error})`);
      return false;
    }
    const sent = await gateway("sendVerificationMessage", {
      phone_number: phone,
      request_id: check.result.request_id,
      code,
      ttl: CODE_TTL_SECONDS, // не доставлен за это время — деньги возвращаются
    });
    if (!sent.ok) console.log(`telegram: send failed (${sent.error})`);
    return sent.ok;
  } catch (e) {
    console.log(`telegram: ${e}`);
    return false;
  }
}

/**
 * Запасной путь — SMS. Провайдер ещё не выбран, поэтому пока всегда false.
 * Когда выберем (например, местный оператор или агрегатор), здесь появится его вызов.
 */
async function sendSms(_phone: string, _code: string): Promise<boolean> {
  if (!Deno.env.get("SMS_API_URL")) {
    console.log("sms: provider is not configured");
    return false;
  }
  return false;
}

Deno.serve(async (req) => {
  const raw = await req.text();
  const secret = (Deno.env.get("SEND_SMS_HOOK_SECRET") ?? "").replace("v1,whsec_", "");
  let data: HookPayload;
  try {
    data = new Webhook(secret).verify(raw, Object.fromEntries(req.headers)) as HookPayload;
  } catch {
    return hookError(401, "Invalid hook signature");
  }

  const phone = toE164(data.user.phone ?? "");
  const code = data.sms.otp;
  if (phone.length < 8 || !/^\d{4,8}$/.test(code)) return hookError(400, "Bad phone or code");

  if (await sendTelegram(phone, code)) return reply(200, {});
  if (await sendSms(phone, code)) return reply(200, {});
  return hookError(503, "Could not deliver the code via Telegram or SMS");
});
