import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { requireUser, handleGuardError, errorResponse } from "@/lib/server/email";
import {
  scraperConfigured,
  fetchVideoStats,
  fetchComments,
  fetchUserAvatar,
  normalizeUsername,
  ScraperError,
  type VideoStats,
} from "@/lib/server/scraper";

type StatKey = keyof Pick<
  VideoStats,
  "like_count" | "comment_count" | "view_count" | "share_count" | "reshare_count" | "save_count" | "author_follower_count"
>;

const ACTION_LABELS: Record<StatKey | "comment", string> = {
  like_count: "Like the post",
  comment_count: "Comment on the post",
  comment: "Comment on the post",
  view_count: "Watch the post",
  share_count: "Share the post",
  reshare_count: "Repost the post",
  save_count: "Save the post",
  author_follower_count: "Follow the creator",
};

const TASK_STATS: Record<string, StatKey[]> = {
  like: ["like_count"],
  comment: ["comment_count"],
  save: ["save_count"],
  watch: ["view_count"],
  follow: ["author_follower_count"],
  combo_mini: ["like_count", "comment_count"],
  combo_large: ["like_count", "comment_count", "save_count", "share_count", "reshare_count"],
};

const TASK_NEEDS_COMMENT = new Set(["comment", "combo_mini", "combo_large"]);

/**
 * Automatic Browse Contents verification.
 *
 * Compares fresh scraper stats against the baseline snapshot taken when the
 * task was opened. Pass → approved submission + points credited immediately.
 * Fail → { status: "failed", missing } naming each incomplete action; no
 * submission row is written so the user can retry verification.
 * Scraper unconfigured / no baseline → { status: "manual" } and the client
 * falls back to the existing pending-submission flow for admin review.
 */
export const Route = createFileRoute("/api/public/tasks/verify")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        try {
          const { userId } = await requireUser(request);

          const body = await request.json().catch(() => ({}));
          const parsed = z.object({ adId: z.string().uuid() }).safeParse(body);
          if (!parsed.success) return errorResponse("invalid_input", 400);
          const { adId } = parsed.data;

          if (!scraperConfigured()) {
            return Response.json({ status: "manual", configured: false });
          }

          const admin = (
            await import("@/integrations/supabase/client.server")
          ).getSupabaseAdmin();

          const { data: ad } = await admin
            .from("ads")
            .select("id, tiktok_post_url, task_type, points_per_task, completed_count")
            .eq("id", adId)
            .maybeSingle();
          if (!ad) return errorResponse("ad_not_found", 404);

          const { data: profile } = await admin
            .from("profiles")
            .select("tiktok_username, tik_points, avatar_url")
            .eq("user_id", userId)
            .maybeSingle();
          if (!profile) return errorResponse("profile_not_found", 404);

          // Already credited (approved submission exists) — idempotent pass.
          const { data: existingSubmission } = await admin
            .from("task_submissions")
            .select("id, status, points_awarded")
            .eq("user_id", userId)
            .eq("ad_id", adId)
            .in("status", ["approved", "pending"])
            .order("created_at", { ascending: false })
            .limit(1)
            .maybeSingle();
          if (existingSubmission?.status === "approved") {
            return Response.json({ status: "approved", points: existingSubmission.points_awarded ?? ad.points_per_task, alreadyCredited: true });
          }
          if (existingSubmission?.status === "pending") {
            return Response.json({ status: "manual", configured: true, reason: "pending_exists" });
          }

          const { data: snapshot } = await admin
            .from("task_verification_snapshots")
            .select("baseline_stats")
            .eq("user_id", userId)
            .eq("ad_id", adId)
            .maybeSingle();
          if (!snapshot) {
            return Response.json({ status: "manual", configured: true, reason: "no_baseline" });
          }
          const baseline = snapshot.baseline_stats as Partial<VideoStats>;

          let fresh: VideoStats;
          try {
            fresh = await fetchVideoStats(ad.tiktok_post_url as string);
          } catch (err) {
            if (err instanceof ScraperError) {
              return Response.json({ status: "manual", configured: true, reason: "scraper_unavailable", error: err.code });
            }
            throw err;
          }
          await admin
            .from("ad_stats_cache")
            .upsert({ ad_id: adId, stats: fresh, fetched_at: new Date().toISOString() }, { onConflict: "ad_id" });

          // Sync the user's TikTok avatar onto their TrendUp profile.
          const ttUsername = String(profile.tiktok_username ?? "");
          if (ttUsername && ttUsername !== "pending_username") {
            try {
              const avatar = await fetchUserAvatar(ttUsername);
              if (avatar && avatar !== profile.avatar_url) {
                await admin.from("profiles").update({ avatar_url: avatar }).eq("user_id", userId);
              }
            } catch {
              // avatar sync is best-effort only
            }
          }

          const missing: string[] = [];
          const required = TASK_STATS[String(ad.task_type)] ?? [];
          for (const key of required) {
            const base = baseline[key];
            const now = fresh[key];
            if (base == null || now == null || now < base + 1) {
              missing.push(ACTION_LABELS[key]);
            }
          }

          if (TASK_NEEDS_COMMENT.has(String(ad.task_type))) {
            let commentFound = false;
            try {
              const comments = await fetchComments(ad.tiktok_post_url as string);
              const { data: gen } = await admin
                .from("generated_comments")
                .select("comment_text")
                .eq("user_id", userId)
                .eq("ad_id", adId)
                .order("created_at", { ascending: false })
                .limit(1)
                .maybeSingle();
              const expected = gen?.comment_text ? String(gen.comment_text).trim() : null;
              const mine = normalizeUsername(ttUsername);
              commentFound = comments.some((c) => {
                if (mine === "pending_username" || mine === "") return false;
                if (normalizeUsername(c.username) !== mine) return false;
                return !expected || c.text.trim() === expected;
              });
            } catch {
              commentFound = false;
            }
            if (!commentFound && !missing.includes(ACTION_LABELS.comment)) {
              missing.push(ACTION_LABELS.comment);
            }
          }

          if (missing.length > 0) {
            return Response.json({
              status: "failed",
              missing,
              message: `Not verified yet. Please complete: ${missing.join(", ")} — then tap Verify again.`,
            });
          }

          const points = Number(ad.points_per_task ?? 0);
          const referenceId = `task:${adId}:${userId}`;

          const { data: priorTx } = await admin
            .from("transactions")
            .select("id")
            .eq("reference_id", referenceId)
            .maybeSingle();
          if (priorTx) {
            return Response.json({ status: "approved", points, alreadyCredited: true });
          }

          const { data: submission, error: subErr } = await admin
            .from("task_submissions")
            .insert({
              user_id: userId,
              ad_id: adId,
              status: "approved",
              points_awarded: points,
              screenshot_urls: [],
            })
            .select("id")
            .single();
          if (subErr) return errorResponse("submission_failed", 500);

          const { error: txErr } = await admin.from("transactions").insert({
            user_id: userId,
            amount: points,
            type: "task_reward",
            description: `Browse Contents task reward (${String(ad.task_type)})`,
            reference_id: referenceId,
          });
          if (txErr) return errorResponse("credit_failed", 500);

          await admin
            .from("profiles")
            .update({ tik_points: Number(profile.tik_points ?? 0) + points })
            .eq("user_id", userId);
          await admin
            .from("ads")
            .update({ completed_count: Number(ad.completed_count ?? 0) + 1 })
            .eq("id", adId);
          await admin.from("notifications").insert({
            user_id: userId,
            type: "task_approved",
            title: "Task approved!",
            message: `Your submission was approved. You earned ${points} SP.`,
            reference_id: submission.id,
          });

          return Response.json({ status: "approved", points });
        } catch (err) {
          return handleGuardError(err);
        }
      },
    },
  },
});
