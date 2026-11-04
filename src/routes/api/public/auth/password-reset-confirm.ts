import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  findAuthUserByEmail,
  handleGuardError,
  errorResponse,
} from "@/lib/server/email";

export const Route = createFileRoute("/api/public/auth/password-reset-confirm")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          const body = await request.json().catch(() => ({}));
          const parsed = z
            .object({
              email: z.string().email().max(320),
              code: z.string().regex(/^\d{6}$/),
              password: z.string().min(6).max(128),
            })
            .safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);
          const email = parsed.data.email.trim().toLowerCase();

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          // Consume the newest unverified, unexpired code for this email.
          const { data: row } = await admin
            .from("email_verifications")
            .select()
            .eq("email", email)
            .eq("code", parsed.data.code)
            .eq("verification_type", "password_reset")
            .is("verified_at", null)
            .gt("expires_at", new Date().toISOString())
            .order("created_at", { ascending: false })
            .limit(1)
            .maybeSingle();
          if (!row) return errorResponse("invalid_or_expired_code", 400);

          const user = await findAuthUserByEmail(admin, email);
          if (!user) return errorResponse("user_not_found", 404);

          const { error: updateError } = await admin.auth.admin.updateUserById(user.id, {
            password: parsed.data.password,
          });
          if (updateError) return errorResponse("password_update_failed", 500);

          // Invalidate existing sessions so old ones can't be reused.
          try {
            await admin.auth.admin.signOut(user.id, "global");
          } catch {
            // optional hardening only
          }

          // Consume this code and any older outstanding ones.
          await admin
            .from("email_verifications")
            .update({ verified_at: new Date().toISOString() })
            .eq("email", email)
            .eq("verification_type", "password_reset")
            .is("verified_at", null);

          return Response.json({ success: true });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
