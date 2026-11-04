# TrendUp Engagement System — Build Plan

Order is fixed: plan → database SQL (applied live via psql) → snapshot update → app code → test each step. Per-todo testing before moving on, per the build protocol in `AGENTS.md`.

## Outstanding input (blocks final wiring, not the build)
- The TikTok scraper API endpoints (profile data, post stats by post link). Build everything against an adapter (`src/lib/server/scraper.ts`) with configurable base URL + auth in `app_settings`, and a clearly marked local stub mode until you share the real endpoints. Final verification of scraping runs once endpoints arrive.

## Phase 1 — Dashboard: success rate
1. DB: add `profiles.success_rate` (default 0, 0–100), plus `success_rate_events` history (user, delta, reason, created_at). Reuse existing engagement outcome events where possible.
2. Logic: new users start at 0; completing a raid or p2p engagement raises it (per engagement tier set by admin in `app_settings`); penalties and failed/missing engagement lower it. Computed from verified events, capped 0–100.
3. App: show success rate on dashboard (client) and per-user in admin user detail.
4. Test: start user at 0, complete verified engagement → rate rises; penalized user → rate falls; assert via SQL and a unit test.

## Phase 2 — Check-in bonuses (admin config + client claim)
1. DB: extend check-in tables — `checkin_config` row set in `platform_settings`/new `checkin_settings` (enabled, daily points, streak multipliers, cooldown) and `checkin_milestones` rows already exist; add milestone reward values editable by admin, and an audit trail `checkin_awards` (who, which bonus, points, when).
2. Client: check-in card on dashboard with claim button, streak display, milestone progress; one claim per day enforced server-side (RPC), not in the UI.
3. Admin: Settings → Points & Bonuses gets a Check-in Bonuses section after Welcome Bonus: toggle, daily/streak points, milestone list editor (add/edit/remove milestone day + reward), manual points adjust.
4. Test: claim once → credited; second claim same day → rejected; milestone day reached → milestone bonus credited; admin edits values → next claim uses new values.

## Phase 3 — Raid overhaul
1. Remove the "Raid announcements will appear here…" placeholder: show admin announcements when they exist, hide the block entirely when empty.
2. DB: `raid_settings` (or extend `raid_sessions` config): submission window (open/close time, e.g. daily 7pm start), links allowed per user (default 1), engagement duration after start, participate reward, non-participate debit, per-day raid link.
3. Client raid page:
   - "Add Post" button top-right after the banner; opens modal to submit post link(s).
   - Button inactive outside the submission window; when inactive it shows a live countdown to the next window opening (e.g. 10 min left to 7pm), timers live on the buttons themselves.
   - Submitters can edit their link while the window is open.
   - "How the raid works" updated with step 4: submit → wait for engagement time → engage with every post (hold like 3s, drop emoji comment, save) → non-participants get debited, participants rewarded.
4. Verification engine (server, `src/lib/server/raid-verify.ts`):
   - Store submitter usernames per raid.
   - After raid end (scheduled check when the window closes / cron-style sweep), fetch each submitted post's data from the scraper API (views, hearts, comments, saves, shares, reposts).
   - For each post, compare commenter usernames in post data against submitter usernames; missing submitters are debited, found commenters are rewarded (amounts from admin settings). Every link is verified; one verification run per raid, results logged to `raid_participations` + `transactions`.
5. Admin: Raid Manager settings for all values above; a verification log per raid (credited/debited users and amounts).
6. Test: with stub scraper returning known usernames, simulate a raid end → only absent users debited; re-run is idempotent (no double debit).

## Phase 4 — Browse content (swipe feed)
1. Feed ranks posts by reward value, highest first, shown one at a time (Tinder-style swipe card, not list/grid).
2. Card shows: profile image (refreshed from scraper profile endpoint, cached 3 days), display name, username, following, followers, hearts, videos count; Skip and Engage buttons.
3. Skip hides the post for that user until the next day (or until the feed is short on content, then it recycles).
4. Engage opens a step-by-step modal:
   - Step 1: "Generate comment" → AI generates a humanized comment from the advertiser's brief (uses existing `ai_config`/`ai_prompts` and `generated_comments`), with copy button.
   - Step 2: "Open post" → opens the TikTok post; on open we call the scraper for the post's current stats and cache them as the baseline.
   - Step 3: instructions — hold like 3s, post the comment, save, share to the group chat (link from admin Social settings, populated everywhere the group chat is mentioned).
   - Step 4: "Verify" → second scraper call, compare against baseline within the 2-minute window; each metric must increase by ≥1, else the modal tells the user what to complete before crediting. Verified → reward credited (leaderboard points).
5. Admin: leaderboard setting for points earned per verified engagement; social group-chat link setting.
6. Test: simulated baseline → verify flow credits once; no-metric-change → user told to complete engagement, nothing credited.

## Phase 5 — Leaderboard
1. Fully responsive on all screen sizes.
2. Fix reward/auto-reward processing on both admin and client sides (award job idempotent, no double payouts).
3. Separate the currencies clearly: leaderboard points (climb the ladder, earned by engaging) vs streak points (in-app balance; the prize for top leaderboard ranks). Admin sets both amounts — per-engagement leaderboard points from Phase 4 settings, and streak-point prizes in the existing leaderboard settings.
4. Test: top-rank award pays streak points once per cycle; responsive check at phone/tablet/desktop widths.

## Phase 6 — Profile
1. On join, fetch the TikTok profile via the scraper profile endpoint: use the TikTok avatar URL, display name, username, following, followers, videos, hearts; avatar refreshes every 3 days.
2. Verification badge next to the username/display name, TikTok-style.
3. Remove "Edit profile" from the profile page (keep it only in Personal Information).
4. Remove the TikTok identity card (replaced by the stats block above).
5. Test: profile renders scraper data with 3-day refresh; verify badge placement; no edit button on profile page.

## Execution rules
- Every phase: SQL first (psql, live DB), then `database/schema.sql` regenerated, then app code, then test that todo, then next.
- All points/amounts/window times come from admin-configurable settings — nothing hardcoded.
- Scraper calls happen server-side only; keys stay in server config.
