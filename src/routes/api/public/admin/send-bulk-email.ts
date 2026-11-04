import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  requireAdmin,
  getEnabledSmtpConfig,
  wrapEmailShell,
  sendEmail,
  logDelivery,
  handleGuardError,
  errorResponse,
} from "@/lib/server/email";

interface AuthUserLike {
  id: string;
  email?: string | null;
  email_confirmed_at?: string | null;
  last_sign_in_at?: string | null;
}

/** Fetch all auth users (paged). */
async function listAllUsers(
  admin: never
): Promise<AuthUserLike[]> {
  const users: AuthUserLike[] = [];
  let page = 1;
  for (let i = 0; i < 100; i++) {
    const { data, error } = await (admin as unknown as {
      auth: {
        admin: {
          listUsers: (p: { page: number; perPage: number }) => Promise<{
            data: { users: AuthUserLike[] } | null;
            error: unknown;
          }>;
        };
      };
    }).auth.admin.listUsers({ page, perPage: 200 });
    if (error) throw new Error("user_lookup_failed");
    const batch = data?.users ?? [];
    users.push(...batch);
    if (batch.length < 200) break;
    page += 1;
  }
  return users;
}

/**
 * Send an email campaign through the admin-panel SMTP configuration
 * (replaces the missing `send-bulk-email` edge function).
 * Body: { campaignId } or { subject, bodyHtml, audience }.
 */
export const Route = createFileRoute("/api/public/admin/send-bulk-email")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          await requireAdmin(request);

          const body = await request.json().catch(() => ({}));
          const parsed = z
            .union([
              z.object({ campaignId: z.string().uuid() }),
              z.object({
                subject: z.string().min(1).max(200),
                bodyHtml: z.string().min(1).max(200_000),
                audience: z.enum(["all", "active", "verified"]).default("all"),
              }),
            ])
            .safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          const cfg = await getEnabledSmtpConfig();
          if (!cfg) return errorResponse("email_not_configured", 503);

          let subject: string;
          let bodyHtml: string;
          let audience: "all" | "active" | "verified";
          let campaignId: string | null = null;

          if ("campaignId" in parsed.data) {
            const { data: campaign, error } = await admin
              .from("email_campaigns")
              .select()
              .eq("id", parsed.data.campaignId)
              .maybeSingle();
            if (error || !campaign) return errorResponse("campaign_not_found", 404);
            campaignId = campaign.id;
            subject = campaign.subject;
            bodyHtml = campaign.body_html;
            audience = campaign.audience ?? "all";
            await admin
              .from("email_campaigns")
              .update({ status: "sending" })
              .eq("id", campaignId);
          } else {
            subject = parsed.data.subject;
            bodyHtml = parsed.data.bodyHtml;
            audience = parsed.data.audience;
          }

          const users = await listAllUsers(admin);
          const activeCutoff = Date.now() - 30 * 24 * 60 * 60 * 1000;
          const recipients = users
            .filter((u) => !!u.email)
            .filter((u) => {
              if (audience === "verified") return !!u.email_confirmed_at;
              if (audience === "active") {
                const t = u.last_sign_in_at ? Date.parse(u.last_sign_in_at) : 0;
                return t >= activeCutoff;
              }
              return true;
            })
            .map((u) => u.email as string)
            .slice(0, 500);

          let sent = 0;
          let failed = 0;
          let lastError: string | null = null;
          const html = wrapEmailShell(cfg, bodyHtml);

          for (const to of recipients) {
            const result = await sendEmail(cfg, { to, subject, html });
            if (result.ok) {
              sent += 1;
            } else {
              failed += 1;
              lastError = result.error ?? "send_failed";
            }
            await logDelivery({
              to,
              subject,
              templateKey: campaignId ? `campaign:${campaignId}` : "adhoc",
              status: result.ok ? "sent" : "failed",
              error: result.error ?? null,
            });
          }

          if (campaignId) {
            await admin
              .from("email_campaigns")
              .update({
                status: recipients.length === 0 || sent > 0 ? "sent" : "failed",
                recipient_count: recipients.length,
                sent_at: new Date().toISOString(),
                last_error: lastError,
              })
              .eq("id", campaignId);
          }

          return Response.json({ success: true, sent, failed, total: recipients.length });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
