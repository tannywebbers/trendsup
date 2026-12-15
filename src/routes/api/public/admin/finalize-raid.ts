import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { requireAdmin, handleGuardError, errorResponse } from "@/lib/server/email";
import { scraperConfigured, fetchComments, normalizeUsername } from "@/lib/server/scraper";

/**
 * End-of-raid contest finalization.
 *
 * For each submitted raid post (sequentially, so scraper billing stays in
 * request order): scrape the post's comments and credit the configured
 * participation reward only to users who BOTH submitted a raid post in this
 * session window AND commented on the post. Commenters who never submitted
 * are ignored. Results are recorded in raid_verifications (unique per post),
 * so re-running the finalizer never double-credits.
 */
export const Route = createFileRoute("/api/public/admin/finalize-raid")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          await requireAdmin(request);

          const body = await request.json().catch(() => ({}));
          const parsed = z.object({ sessionId: z.string().uuid() }).safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);
          const { sessionId } = parsed.data;

          if (!scraperConfigured()) {
            return Response.json({ ok: false, configured: false, error: "scraper_not_configured" }, { status: 503 });
          }

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          const { data: session } = await admin
            .from("raid_sessions")
            .select("*")
            .eq("id", sessionId)
            .maybeSingle();
          if (!session) return errorResponse("session_not_found", 404);

          const { data: settings } = await admin
            .from("platform_settings")
            .select("value")
            .eq("key", "raid_settings")
            .maybeSingle();
          const reward = Number((settings?.value as any)?.participation_reward ?? 5) || 5;

          // Posts already processed stay processed (unique raid_post_id).
          const { data: done } = await admin
            .from("raid_verifications")
            .select("raid_post_id")
            .eq("session_id", sessionId);
          const doneIds = new Set((done ?? []).map((d: any) => d.raid_post_id));

          let postsQuery = admin
            .from("raid_posts")
            .select("id, user_id, post_url, created_at")
            .order("created_at", { ascending: true });
          if (session.post_window_start && session.post_window_end) {
            postsQuery = postsQuery
              .gte("created_at", session.post_window_start)
              .lte("created_at", session.post_window_end);
          }
          const { data: posts } = await postsQuery;
          const pendingPosts = (posts ?? []).filter((p: any) => !doneIds.has(p.id));

          // Submitters of any post in this window are eligible to be credited.
          const submitterIds = Array.from(new Set((posts ?? []).map((p: any) => p.user_id as string)));
          const { data: submitterProfiles } = submitterIds.length
            ? await admin
                .from("profiles")
                .select("user_id, tiktok_username, tik_points")
                .in("user_id", submitterIds)
            : { data: [] as any[] };
          const byUsername = new Map<string, any>();
          for (const p of submitterProfiles ?? []) {
            const key = normalizeUsername((p as any).tiktok_username);
            if (key && key !== "pending_username") byUsername.set(key, p);
          }

          let processed = 0;
          let creditedTotal = 0;
          const failures: { raidPostId: string; error: string }[] = [];

          for (const post of pendingPosts) {
            let comments;
            try {
              comments = await fetchComments(post.post_url as string);
            } catch (err) {
              failures.push({
                raidPostId: post.id as string,
                error: err instanceof Error ? err.message : "scraper_error",
              });
              continue;
            }

            const commenterUsernames = new Set<string>(comments.map((c: any) => normalizeUsername(c.username)));
            const matched = [...commenterUsernames]
              .map((u: string) => byUsername.get(u))
              .filter(Boolean);

            let credited = 0;
            for (const user of matched) {
              const referenceId = `raid:${post.id}:${user.user_id}`;
              const { data: priorTx } = await admin
                .from("transactions")
                .select("id")
                .eq("reference_id", referenceId)
                .maybeSingle();
              if (priorTx) {
                credited++;
                continue;
              }
              const { error: txErr } = await admin.from("transactions").insert({
                user_id: user.user_id,
                amount: reward,
                type: "raid_reward",
                description: "Raid participation reward",
                reference_id: referenceId,
              });
              if (txErr) continue;
              await admin
                .from("profiles")
                .update({ tik_points: Number(user.tik_points ?? 0) + reward })
                .eq("user_id", user.user_id);
              const { data: part } = await admin
                .from("raid_participations")
                .select("id, points_awarded")
                .eq("session_id", sessionId)
                .eq("user_id", user.user_id)
                .maybeSingle();
              if (part) {
                await admin
                  .from("raid_participations")
                  .update({
                    status: "completed",
                    points_awarded: Number(part.points_awarded ?? 0) + reward,
                    completed_at: new Date().toISOString(),
                  })
                  .eq("id", part.id);
              } else {
                await admin.from("raid_participations").insert({
                  session_id: sessionId,
                  user_id: user.user_id,
                  status: "completed",
                  points_awarded: reward,
                  completed_at: new Date().toISOString(),
                });
              }
              await admin.from("notifications").insert({
                user_id: user.user_id,
                type: "raid",
                title: "Raid reward earned!",
                message: `You commented on a raid post and earned ${reward} SP.`,
                reference_id: post.id,
              });
              credited++;
            }

            const { error: verErr } = await admin.from("raid_verifications").insert({
              session_id: sessionId,
              raid_post_id: post.id,
              comments_scanned: comments.length,
              matched_users: matched.length,
              credited_users: credited,
              reward_points: reward,
            });
            if (!verErr) {
              processed++;
              creditedTotal += credited;
            }
          }

          return Response.json({
            ok: true,
            processed,
            skipped: pendingPosts.length - processed - failures.length,
            creditedTotal,
            rewardPerUser: reward,
            failures,
          });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
