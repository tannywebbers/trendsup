import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { requireUser, handleGuardError, errorResponse } from "@/lib/server/email";
import { scraperConfigured, fetchVideoStats, ScraperError } from "@/lib/server/scraper";

/**
 * Capture the baseline TikTok stats for a Browse Contents task when the user
 * opens it, so Verify can compare live counters against this snapshot.
 * Soft-fails (200 + ok:false) when the scraper is not configured/reachable —
 * the client then stays on the manual pending-submission flow.
 */
export const Route = createFileRoute("/api/public/tasks/snapshot")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          const { userId } = await requireUser(request);

          const body = await request.json().catch(() => ({}));
          const parsed = z.object({ adId: z.string().uuid() }).safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);
          const { adId } = parsed.data;

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          const { data: existing } = await admin
            .from("task_verification_snapshots")
            .select("id")
            .eq("user_id", userId)
            .eq("ad_id", adId)
            .maybeSingle();
          if (existing) return Response.json({ ok: true, baselineCaptured: true, exists: true });

          if (!scraperConfigured()) {
            return Response.json({ ok: false, configured: false, baselineCaptured: false });
          }

          const { data: ad } = await admin
            .from("ads")
            .select("id, tiktok_post_url")
            .eq("id", adId)
            .maybeSingle();
          if (!ad) return errorResponse("ad_not_found", 404);

          let stats: Awaited<ReturnType<typeof fetchVideoStats>> | null = null;
          const { data: cache } = await admin
            .from("ad_stats_cache")
            .select("stats, fetched_at")
            .eq("ad_id", adId)
            .maybeSingle();
          const cacheAgeMs = cache?.fetched_at
            ? Date.now() - new Date(cache.fetched_at as string).getTime()
            : Infinity;
          if (cache?.stats && cacheAgeMs < 10 * 60 * 1000) {
            stats = cache.stats as typeof stats;
          } else {
            try {
              stats = await fetchVideoStats(ad.tiktok_post_url as string);
            } catch (err) {
              if (err instanceof ScraperError) {
                return Response.json({ ok: false, configured: true, baselineCaptured: false, error: err.code });
              }
              throw err;
            }
            await admin
              .from("ad_stats_cache")
              .upsert({ ad_id: adId, stats, fetched_at: new Date().toISOString() }, { onConflict: "ad_id" });
          }

          const { error } = await admin
            .from("task_verification_snapshots")
            .upsert(
              { user_id: userId, ad_id: adId, baseline_stats: stats },
              { onConflict: "user_id,ad_id", ignoreDuplicates: true },
            );
          if (error) return errorResponse("snapshot_failed", 500);

          return Response.json({ ok: true, baselineCaptured: true, exists: false });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
