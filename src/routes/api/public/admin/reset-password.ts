import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { requireAdmin, handleGuardError, errorResponse } from "@/lib/server/email";

/**
 * Admin password reset (replaces the missing `admin-reset-password` edge
 * function). Caller must be signed in and have the admin role.
 */
export const Route = createFileRoute("/api/public/admin/reset-password")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          await requireAdmin(request);

          const body = await request.json().catch(() => ({}));
          const parsed = z
            .object({ userId: z.string().uuid(), password: z.string().min(6).max(128) })
            .safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();
          const { error } = await admin.auth.admin.updateUserById(parsed.data.userId, {
            password: parsed.data.password,
          });
          if (error) return errorResponse("password_update_failed", 500);

          try {
            await admin.auth.admin.signOut(parsed.data.userId, "global");
          } catch {
            // optional hardening only
          }
          return Response.json({ success: true });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
