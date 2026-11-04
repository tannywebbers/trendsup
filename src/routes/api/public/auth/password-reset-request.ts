import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  getEnabledSmtpConfig,
  findAuthUserByEmail,
  renderTemplate,
  wrapEmailShell,
  sendEmail,
  logDelivery,
  handleGuardError,
  errorResponse,
} from "@/lib/server/email";

export const Route = createFileRoute("/api/public/auth/password-reset-request")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          const body = await request.json().catch(() => ({}));
          const parsed = z
            .object({ email: z.string().email().max(320) })
            .safeParse(body);
          if (!parsed.success) return errorResponse("invalid_email", 400);
          const email = parsed.data.email.trim().toLowerCase();

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          // Rate limit: max 3 codes per email per hour.
          const oneHourAgo = new Date(Date.now() - 60 * 60 * 1000).toISOString();
          const { count } = await admin
            .from("email_verifications")
            .select("id", { count: "exact", head: true })
            .eq("email", email)
            .eq("verification_type", "password_reset")
            .gt("created_at", oneHourAgo);
          if ((count ?? 0) >= 3) return errorResponse("too_many_requests", 429);

          const cfg = await getEnabledSmtpConfig();
          if (!cfg) return errorResponse("email_not_configured", 503);

          const user = await findAuthUserByEmail(admin, email);
          if (!user) {
            // Generic response: never reveal whether the account exists.
            return Response.json({ success: true, expiresInMinutes: 20 });
          }

          const code = String(Math.floor(100000 + Math.random() * 900000));
          const expiresAt = new Date(Date.now() + 20 * 60 * 1000).toISOString();
          const { data: row, error: insertError } = await admin
            .from("email_verifications")
            .insert({
              email,
              user_id: user.id,
              code,
              verification_type: "password_reset",
              expires_at: expiresAt,
            })
            .select("id")
            .single();
          if (insertError || !row) return errorResponse("storage_failed", 500);

          const rendered = await renderTemplate("password_reset_code", {
            code,
            email,
            expires_in: "20 minutes",
          });
          const inner =
            rendered?.html ??
            `<h2 style="margin-top:0;">Password reset</h2>
             <p>Use this verification code to set a new password:</p>
             <div style="font-size:34px;font-weight:700;letter-spacing:10px;text-align:center;padding:18px;background:#f3f4f6;border-radius:10px;">${code}</div>
             <p>This code expires in 20 minutes. If you didn't request a password reset, you can ignore this email.</p>`;
          const html = wrapEmailShell(cfg, inner);
          const subject = rendered?.subject ?? "Your password reset code";

          const result = await sendEmail(cfg, { to: email, subject, html });
          await logDelivery({
            to: email,
            subject,
            templateKey: "password_reset_code",
            status: result.ok ? "sent" : "failed",
            error: result.error ?? null,
          });

          if (!result.ok) {
            // Remove the code so it can't be used after a failed delivery.
            await admin.from("email_verifications").delete().eq("id", (row as { id: string }).id);
            return errorResponse("send_failed", 503);
          }

          return Response.json({ success: true, expiresInMinutes: 20 });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
