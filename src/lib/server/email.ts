/**
 * Server-side email service.
 *
 * Sends email through the SMTP/API configuration stored by the admin panel
 * (Admin → Email & SMTP, `smtp_config` table). Works over the provider HTTP
 * APIs (Brevo, SendGrid, Resend, Mailgun) so it runs on the edge runtime —
 * raw TCP SMTP is not available there.
 *
 * Everything here must be called from a server handler (server route or
 * createServerFn). It reads env only inside function bodies and loads the
 * admin client lazily.
 */

export interface SmtpConfigRow {
  id: string;
  host: string | null;
  port: number | null;
  username: string | null;
  from_name: string | null;
  from_email: string | null;
  smtp_password: string | null;
  is_enabled: boolean;
}

export interface SendPayload {
  to: string;
  subject: string;
  html: string;
  text?: string;
}

export interface SendResult {
  ok: boolean;
  provider?: string;
  error?: string;
}

type AdminClient = Awaited<ReturnType<typeof getAdmin>>;

async function getAdmin(): Promise<NonNullable<unknown>> {
  const { getSupabaseAdmin } = await import("@/integrations/supabase/client.server");
  return getSupabaseAdmin();
}

/** The enabled smtp_config row, or null when email is not configured. */
export async function getEnabledSmtpConfig(): Promise<SmtpConfigRow | null> {
  const admin = (await getAdmin()) as never as {
    from: (t: string) => {
      select: () => {
        eq: () => {
          maybeSingle: () => Promise<{ data: SmtpConfigRow | null; error: unknown }>;
        };
      };
    };
  };
  const { data, error } = await admin
    .from("smtp_config")
    .select()
    .eq("is_enabled", true)
    .maybeSingle();
  if (error) throw new Error("smtp_config_read_failed");
  return data ?? null;
}

export function detectProvider(cfg: SmtpConfigRow): "brevo" | "sendgrid" | "resend" | "mailgun" {
  const key = cfg.smtp_password ?? "";
  if (key.startsWith("xkeysib-")) return "brevo";
  if (key.startsWith("SG.")) return "sendgrid";
  if (key.startsWith("re_")) return "resend";
  if (key.startsWith("key-")) return "mailgun";
  if ((cfg.host ?? "").includes("brevo") || (cfg.host ?? "").includes("sendinblue")) return "brevo";
  if ((cfg.host ?? "").includes("sendgrid")) return "sendgrid";
  if ((cfg.host ?? "").includes("resend")) return "resend";
  if ((cfg.host ?? "").includes("mailgun")) return "mailgun";
  return "brevo"; // the admin panel historically stores a Brevo API key
}

async function postJson(url: string, headers: Record<string, string>, body: unknown) {
  const res = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const detail = await res.text().catch(() => "");
    return { ok: false as const, error: `${res.status}: ${detail.slice(0, 300)}` };
  }
  return { ok: true as const, error: undefined as string | undefined };
}

/** Send one email through the configured provider. */
export async function sendEmail(
  cfg: SmtpConfigRow,
  payload: SendPayload
): Promise<SendResult> {
  const provider = detectProvider(cfg);
  const apiKey = cfg.smtp_password ?? "";
  const fromEmail = cfg.from_email ?? "";
  const fromName = cfg.from_name || "TrendUp";

  try {
    let result: { ok: boolean; error?: string };
    switch (provider) {
      case "brevo":
        result = await postJson(
          "https://api.brevo.com/v3/smtp/email",
          { "api-key": apiKey },
          {
            sender: { name: fromName, email: fromEmail },
            to: [{ email: payload.to }],
            subject: payload.subject,
            htmlContent: payload.html,
            textContent: payload.text,
          }
        );
        break;
      case "sendgrid":
        result = await postJson(
          "https://api.sendgrid.com/v3/mail/send",
          { Authorization: `Bearer ${apiKey}` },
          {
            personalizations: [{ to: [{ email: payload.to }] }],
            from: { email: fromEmail, name: fromName },
            subject: payload.subject,
            content: [{ type: "text/html", value: payload.html }],
          }
        );
        break;
      case "resend":
        result = await postJson(
          "https://api.resend.com/emails",
          { Authorization: `Bearer ${apiKey}` },
          {
            from: `${fromName} <${fromEmail}>`,
            to: [payload.to],
            subject: payload.subject,
            html: payload.html,
          }
        );
        break;
      case "mailgun": {
        const domain = fromEmail.split("@")[1] ?? "";
        const auth = "Basic " + btoa(`api:${apiKey}`);
        const form = new URLSearchParams({
          from: `${fromName} <${fromEmail}>`,
          to: payload.to,
          subject: payload.subject,
          html: payload.html,
        });
        const res = await fetch(`https://api.mailgun.net/v3/${domain}/messages`, {
          method: "POST",
          headers: { Authorization: auth },
          body: form,
        });
        result = res.ok
          ? { ok: true }
          : { ok: false, error: `mailgun ${res.status}: ${(await res.text()).slice(0, 300)}` };
        break;
      }
    }
    return { ...result, provider };
  } catch (err) {
    return { ok: false, provider, error: err instanceof Error ? err.message : "send_failed" };
  }
}

/** Branded email shell built from the configured sender name. */
export function wrapEmailShell(cfg: { from_name?: string | null }, innerHtml: string): string {
  const brand = cfg.from_name || "TrendUp";
  return `<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:0;background:#f6f7fb;font-family:Segoe UI,Arial,sans-serif;color:#1f2937;">
  <div style="max-width:600px;margin:0 auto;padding:24px 16px;">
    <div style="text-align:center;padding:28px 20px;border-radius:14px 14px 0 0;background:linear-gradient(135deg,#ec4899,#06b6d4);">
      <h1 style="margin:0;color:#ffffff;font-size:26px;">${brand}</h1>
    </div>
    <div style="background:#ffffff;padding:32px 28px;border-radius:0 0 14px 14px;">${innerHtml}</div>
    <p style="text-align:center;font-size:12px;color:#9ca3af;margin-top:24px;">
      © ${new Date().getFullYear()} ${brand}. All rights reserved.
    </p>
  </div>
</body></html>`;
}

/** Render an active template from `email_templates` with {{variable}} substitution. */
export async function renderTemplate(
  key: string,
  vars: Record<string, string>
): Promise<{ subject: string; html: string } | null> {
  const admin = (await getAdmin()) as never as {
    from: (t: string) => {
      select: () => {
        eq: () => {
          eq: () => {
            maybeSingle: () => Promise<{
              data: { subject: string; body_html: string } | null;
              error: unknown;
            }>;
          };
        };
      };
    };
  };
  const { data } = await admin
    .from("email_templates")
    .select()
    .eq("key", key)
    .eq("is_active", true)
    .maybeSingle();
  if (!data) return null;
  let subject = data.subject ?? "";
  let html = data.body_html ?? "";
  for (const [k, v] of Object.entries(vars)) {
    const token = new RegExp(`\\{\\{\\s*${k}\\s*\\}\\}`, "gi");
    subject = subject.replace(token, v);
    html = html.replace(token, v);
  }
  return { subject, html };
}

/** Persist a delivery record (success or failure). Never throws. */
export async function logDelivery(entry: {
  to: string;
  subject: string;
  templateKey?: string | null;
  status: "sent" | "failed";
  error?: string | null;
}): Promise<void> {
  try {
    const admin = (await getAdmin()) as never as {
      from: (t: string) => { insert: (v: unknown) => Promise<{ error: unknown }> };
    };
    await admin.from("email_deliveries").insert({
      to: entry.to,
      subject: entry.subject,
      template_key: entry.templateKey ?? null,
      status: entry.status,
      error: entry.error ?? null,
    });
  } catch {
    // logging must never break the request
  }
}

/** Find an auth user by email (case-insensitive) across all user pages. */
export async function findAuthUserByEmail(
  admin: AdminClient,
  email: string
): Promise<{ id: string; email: string } | null> {
  const target = email.trim().toLowerCase();
  let page = 1;
  for (let i = 0; i < 25; i++) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 200 });
    if (error) throw new Error("user_lookup_failed");
    const users = data?.users ?? [];
    const match = users.find((u) => (u.email ?? "").toLowerCase() === target);
    if (match) return { id: match.id, email: match.email ?? target };
    if (users.length < 200) return null;
    page += 1;
  }
  return null;
}

/**
 * Verify that the request carries a valid Supabase bearer token belonging to
 * an admin (public.user_roles.role = 'admin'). Throws on failure.
 */
export async function requireAdmin(request: Request): Promise<{ userId: string }> {
  const authHeader = request.headers.get("Authorization") ?? "";
  const token = authHeader.replace(/^Bearer\s+/i, "").trim();
  if (!token) throw new Error("unauthorized");

  const admin = (await getAdmin()) as never as {
    auth: {
      admin: {
        getUser: (t: string) => Promise<{ data: { user: { id: string } | null } | null }>;
      };
    };
    from: (t: string) => {
      select: () => {
        eq: () => {
          limit: () => Promise<{ data: Array<{ role: string }> | null; error: unknown }>;
        };
      };
    };
  };
  const { data } = await admin.auth.admin.getUser(token);
  const user = data?.user;
  if (!user) throw new Error("unauthorized");

  const { data: roles } = await admin
    .from("user_roles")
    .select()
    .eq("user_id", user.id)
    .limit(1);
  const isAdmin = (roles ?? []).some((r) => r.role === "admin");
  if (!isAdmin) throw new Error("forbidden");
  return { userId: user.id };
}

export function errorResponse(code: string, status: number) {
  return Response.json({ error: code }, { status });
}

export function handleGuardError(err: unknown) {
  const msg = err instanceof Error ? err.message : "unexpected";
  const map: Record<string, number> = {
    unauthorized: 401,
    forbidden: 403,
    server_not_configured: 503,
    user_lookup_failed: 503,
    smtp_config_read_failed: 503,
  };
  return errorResponse(msg, map[msg] ?? 500);
}
