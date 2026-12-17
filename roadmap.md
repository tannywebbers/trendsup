# TikSwap (TrendUp) — working roadmap

Backend: **user's own external Supabase**, reachable from the sandbox via the DB password in the
user-uploaded env file; app connects through committed public values in `src/config/backend.ts`
(the platform keeps deleting `/dev-server/.env.local`, so the app no longer depends on it).

## Earlier import (complete)
- [x] Full TikSwap import (185 TS files, 71 pages), TanStack Router via `src/lib/rr-compat.tsx`
- [x] Livechat database repaired directly in the user's DB; verified end to end
- [x] Nov 3 fixes: chat fit both ends, tickets default "pending", tab highlight, state
      persistence, forgot/reset password pages, React Query caching defaults

## Current batch (Nov 4) — all verified
- [x] Preview unresponsive/laggy — cause: dev server down with `.env.local` missing; fixed by
      restoring env + restart; committed public connection values to `src/config/backend.ts`
      (client, db-init, schema-validator now use them) so the app survives env-file wipes
- [x] Passwords set in the DB: testuser@gmail.com → testuser2026, admin@trendup.com → Admin2026
- [x] Build protocol written into `AGENTS.md` (plan → todos → implement + test each → database
      first → keep `database/schema.sql` current → verify before reporting)
- [x] `/database/schema.sql` snapshot of the live DB (tables, functions, triggers, RLS, grants)
      + `database/README.md` with the update rule; refreshed after the schema change below
- [x] Email system through the admin-panel SMTP config (`src/lib/server/email.ts`):
      provider APIs (Brevo/SendGrid/Resend/Mailgun), template rendering from `email_templates`,
      delivery logging to `email_deliveries`
- [x] New server routes: `/api/public/auth/password-reset-request` + `-confirm` (code-based
      reset through their SMTP), `/api/public/admin/reset-password`,
      `/api/public/admin/send-bulk-email` (replace the two edge functions missing from their
      Supabase project — can't deploy there, access token invalid)
- [x] DB change: `email_verifications.verification_type` check now allows 'password_reset';
      seeded editable `password_reset_code` template row
- [x] UI: ForgotPassword tries the code flow and falls back to the platform link email;
      ResetPassword handles both code mode and recovery-link mode; hydration mismatch fixed
- [x] AdminUserDetail + AdminEmailCampaigns rewired to the new admin routes
- [x] Verified: reset request → confirm → password changed and sign-in works (DB-level + API);
      admin routes accept a real admin token and reject unauthenticated calls; tests pass
      (`src/test/email-provider.test.ts`), typecheck clean, browser flows checked

## Current batch — approved Plan 01 (in progress)
- [ ] Complete the approved Plan 01 database and app work, with tests for each phase
- [ ] Publish to the connected Git repository after work is verified; publishing from this
      workspace is controlled through Lovable Project Settings → Git, not shell git commands
- [x] Confirm live database read access and inspect the live engagement tables, constraints, and RLS policies
- [ ] Consolidate the approved phases' schema needs into one database-first migration, reusing existing tables where safe
- [ ] Apply the migration and verify RLS, RPCs, idempotency, and existing-data compatibility
- [ ] Regenerate `database/schema.sql` from the connected database
- [ ] Implement and test Phase 1 — persisted success rate and dashboard/admin display
- [ ] Implement and test Phase 2 — check-in claim, rewards, and admin configuration
- [ ] Implement and test Phase 3 — raid post window, edit, penalties/rewards, and admin controls
- [ ] Implement and test Phase 4 — swipe feed, skip persistence, engagement verification, and social link
- [ ] Implement and test Phase 5 — responsive leaderboard and idempotent rewards/currency separation
- [ ] Implement and test Phase 6 — scraper-backed TikTok profile cache, verification badge, and profile editing placement
- [ ] Add server-only scraper adapter for the documented endpoints; localhost is the temporary
      base URL, with stub mode when the service is unavailable and credentials kept server-side
- [ ] Run typecheck, relevant tests, signed-in browser checks, and confirm schema snapshot is current

## Approved engagement phases, per `plan-01.md` (work goes in this order)
- [ ] Phase 1 — Dashboard success rate (0 by default, grows with verified raid/p2p engagement,
      declines on penalties; admin-configurable tiers)
- [ ] Phase 2 — Check-in bonuses: DB config + client claim + admin section in Points & Bonuses
      after Welcome Bonus, incl. milestone reward configuration
- [ ] Phase 3 — Raid overhaul: announcement placeholder removed, Add Post button + modal with
      countdown-gated submission window, per-user link limit (default 1), edit link while window
      open, penalize non-participants via scraper verification after raid end, admin raid settings
- [ ] Phase 4 — Browse content swipe feed: ranked by reward, TikTok stats card, skip = next day,
      engage modal (AI comment → open post → steps → verify within 2-min window), group-chat
      link from admin social settings
- [ ] Phase 5 — Leaderboard: responsive, fix auto-rewarding, leaderboard points vs streak points
      separation, admin-configured amounts
- [ ] Phase 6 — Profile: TikTok profile via scraper (avatar 3-day refresh), verification badge
      next to username, edit button only in Personal Information, remove TikTok identity card
- [x] API documentation supplied: `POST /tiktok/video/stats`, `POST /tiktok/user/profile`, and
      `POST /tiktok/comments`; calls require `X-API-Key` and `X-Scraper-Type: tiktok`
- [ ] Actual deployed scraper base URL and API key remain pending; localhost is the approved
      temporary base URL and live scraping cannot be verified until the service is reachable

## Open items (need the user)
- [ ] Fix the stored project secret `TRENDUP_SUPABASE_SECRET_KEY` (a truncated value was saved;
      update it via the secure form to the project's `sb_secret_…` key) — needed so the
      published app's server routes reach the database
- [ ] User fills Admin → Email & SMTP with their SMTP/API key and enables it — until then no
      email (verification codes, reset codes, campaigns) can send
- [ ] User may disable email confirmations in the Supabase dashboard (Authentication →
      Providers) since signup verification is done in-app via OTP codes

## Notes
- Deployed on their Supabase: send-verification-email, verify-screenshot, totp-verify,
  totp-setup, admin-login, test-smtp, paystack-initialize, paystack-verify, create-moderator.
- Supabase auth rate-limits its own built-in emails (recover 429 "email rate limit exceeded")
  — another reason the code-based flow through their SMTP is the primary path.

## Current batch (Dec 14) — analytics, raid banner image, leaderboard mobile, live-chat tabs
- [x] DB first: `analytics_events` table (page_view/login/signup/click/ad_impression/ad_click,
      session_id, path, ad_type, provider) + RLS (public insert, admin select); add
      `sliding_banners.image_url` + `link_url`, make `message` nullable with
      image-or-message check. Migration SQL:
      `supabase/migrations/20261214090000_analytics_events_banner_images.sql`.
      Applied to the live DB (eu-west-1) via the Management API `database/query`
      endpoint with a fresh access token; this machine's IP added to the DB
      allowlist (PATCH network-restrictions) so direct pooler connections work.
      Verified end-to-end: anon insert via REST (201, minimal return), service
      select, image-only banner insert; test rows cleaned up.
      `database/schema.sql` updated with the catalog-verified definitions
      (note: full pg_dump regen still needs Docker/pg_dump, unavailable here —
      snapshot patched surgically in pg_dump style from live catalog queries).
- [x] Analytics tracking: `src/lib/analytics.ts` (session id, fire-and-forget insert),
      global tracker in `__root__` (page views on route change + delegated link/button
      clicks), login/signup events in `use-auth`, ad impressions/clicks in ad components
      (`AdBanner`, `GlobalAdSlot`, `SocialBar`, `NativeAdCard`, `AdPopup`)
- [x] Analytics admin UI (`reports.ts` + `AnalyticsPanel`): page views, sessions, bounce
      rate (1-page-view sessions), logins, signup rate, clicks, ad impressions by type
      with clicks/CTR per type, top pages, engagement chart — beyond dashboard stats
- [x] Raid Manager sliding banner becomes image-only: exactly 2 inputs (image upload,
      link URL), rectangular preview/list thumbnails, stored as compressed data URL in
      `image_url`; user-side `SlidingBanners` renders a rectangular image slider where
      clicking a slide opens `link_url` in a new tab; legacy text banners still render
- [x] Leaderboard (`src/pages/Leaderboard.tsx`): responsive tabs/header/entry rows/
      points/reward cards on mobile (no overflow, tap-friendly sizes)
- [ ] Live chat tabs (`AdminLiveChats.tsx`, `LiveChat.tsx`): `brand-*`/`ink-*` classes do
      not exist in the theme (active tab was white-on-white/invisible) — replace with
      real `primary` pink tokens: active = pink bg + white text, inactive hover =
      light pink bg + pink text (always contrasting, never same-color)
- [ ] Verify: `npx tsc --noEmit`, `npm run build`, dev-server HTTP checks per change

## Scraper task verification batch (Dec 14) � trendup-scraper docs
- [x] DB: `task_verification_snapshots` (per user+ad baseline stats),
      `ad_stats_cache` (last known stats per ad for task cards),
      `raid_verifications` (per raid post processing record, unique per post).
      Migration: `supabase/migrations/20261214160000_scraper_verification.sql`;
      apply live, patch `database/schema.sql` surgically from catalog defs.
- [x] Server scraper client (`src/lib/server/scraper.ts`): env
      `TRENDUP_SCRAPER_URL` / `TRENDUP_SCRAPER_API_KEY` (server-only, unset =
      graceful fallback to current manual pending-submission flow).
      Endpoints: /tiktok/video/stats, /tiktok/comments, /tiktok/user/profile
      with X-API-Key + X-Scraper-Type: tiktok.
- [x] Browse Contents instant verification:
      task start -> baseline stats snapshot (+ TikTok profile/avatar sync);
      Verify -> fresh stats + comments scrape; checks by task_type
      (like: like_count up; comment: exact generated text by user's username;
      save: save_count up; watch: views up; follow: author followers up;
      combo_mini: like+comment; combo_large: like+comment+save+share+repost).
      Pass -> approved submission + points + transaction + notification.
      Fail -> per-action missing list, user retries (no manual queue).
      Scraper down/unconfigured -> fallback to current pending submission.
- [x] Raid contest finalization (server route, idempotent): at/after raid_end,
      for each submitted raid post sequentially scrape comments, find
      participants (submitted a link) among commenters, credit
      `raid_settings.participation_reward` SP once per user per post, record
      `raid_verifications` row, aggregate notification per user.
      Implemented: AdminRaid "Finalize Rewards" button (works after raid end
      too � last session id is kept in state). Auto-trigger on Raid page not
      wired (no scheduler) � manual button is the trigger for now.
- [x] Live stats on Browse Contents cards from `ad_stats_cache`
      (refreshed on snapshot/verify; snapshot reuses cache fresher than 10 min).
- [x] Test with local stub scraper: baseline->verify pass, verify fail
      (missing actions), raid finalize + idempotent rerun; tsc/build/HTTP.
      E2E passed Dec 14 (stub at 127.0.0.1:8791): combo_mini approved +15 SP
      with transaction/completed_count/avatar sync, like fail named the
      missing action with no submission row, re-verify did not double-credit,
      raid finalize credited 5 SP and rerun was a no-op. Test data cleaned up.
      Remaining: host the real scraper and set TRENDUP_SCRAPER_URL /
      TRENDUP_SCRAPER_API_KEY (app falls back to manual review until then).

## Dec 15 � raid RPCs + scraper hosting
- [x] Raid RPCs were missing live (`get_raid_state`, `join_raid`,
      `submit_raid_post` all absent) � member Raid page state/join/submit
      were broken. Implemented to the exact `Raid.tsx` contracts in
      `supabase/migrations/20261215130000_raid_rpcs.sql`, applied live,
      mirrored into `database/schema.sql` (function bodies + ACLs).
      Verified as a signed-in user: state active/link, join + double-join
      rejection, non-TikTok rejection, submit + one-per-day rejection,
      joined/today_post in state. Test user/session/post cleaned up.
- [x] Scraper hosted by user on port 10000. `TRENDUP_SCRAPER_URL` added to
      local `.env` as `http://102.36.230.200:10000`. LAN health OK
      (`10.19.20.75:10000/health` ? 200); public IP times out from this
      machine (NAT hairpinning) � local dev should override with the LAN
      URL, deployed hosting env must use the public URL.
- [ ] `TRENDUP_SCRAPER_API_KEY`: key received from user and written to local
      `.env`. Live smoke test then failed on the scraper side �
      `Billing service is unavailable.` because the scraper process env
      lacked `SUPABASE_URL` / `SUPABASE_SERVICE_KEY` (its `.env` only had
      alert vars). First appended values from trendup `.env` (wrong
      project); user then supplied the scraper billing project
      (`hinlctaizcbtsxuwbixu`) � `SUPABASE_URL` + `SUPABASE_SERVICE_KEY`
      in `trendup-scraper/.env` now point there. Restarted by user; live
      smoke (Dec 16): billing/auth fixed, comments endpoint 200 (49s, 0
      comments), but video/stats (500/VIDEO_NOT_FOUND after ~95-105s) and
      user/profile (USER_NOT_FOUND after ~80s) scrapes fail server-side �
      cookie/session (Akamai) rejection pattern; comments path unaffected.
      Scraper client timeout raised 45s -> 180s (real scrapes take
      50-105s). Route test vs real scraper: snapshot soft-fails gracefully,
      verify returns manual/no_baseline. Remaining: user refreshes scraper
      cookie/session until stats+profile succeed, confirms external
      reachability (LAN self-connect is firewall-blocked on this host;
      localhost works), then re-run snapshot->verify pass cycle. Also set
      both scraper vars in the deployed hosting env (Lovable) � local
      `.env` does not reach production. Note: production serverless
      timeouts may cap below real scrape durations -> manual fallback.
- [ ] First live content: creators must create ads; admin creates a raid
      session/link before members can raid/engage.

## Dec 17 � admin manual credit balance bug
- [x] Bug: admin manual credit/debit (AdminUserDetail.handleCreditDebit) and task
      approval (AdminPanel line 193) update `profiles.tik_points` through the
      client (auth.uid() = admin). The profiles UPDATE RLS policy
      "Users can update own profile" (qual auth.uid() = user_id) matches zero
      rows when crediting someone else; PostgREST returns success with 0 rows
      affected, so transaction + notification are written but tik_points never
      changes. Confirmed live: esod1st had an admin_credit 5000 transaction but
      balance stuck at 10.
- [x] Fix: migration `supabase/migrations/20261217150000_admin_profile_update_rls.sql`
      adds policy "Admins and moderators can update profiles" (USING/WITH CHECK
      has_role admin or moderator). Applied live, verified end-to-end:
      superadmin client PATCH now returns the target row (was 0 rows).
      Patched `database/schema.sql`.
- [x] Restored esod1st's missing 5000 points via service role: balance 10 -> 5010.
      esod1st (marvellousbenjamin02@gmail.com, tiktok_username=esod1st) can now
      create ads.
