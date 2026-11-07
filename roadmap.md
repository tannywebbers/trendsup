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

## Current batch — approved engagement database setup and scraper configuration
- [ ] Obtain approved read/change access to the user's existing external database; do not enable a
      replacement backend
- [ ] Reconcile the approved Phase 1–6 schema/RPC requirements against the live schema, then apply
      the database changes with explicit grants and owner/admin RLS
- [ ] Regenerate `database/schema.sql` immediately after the schema changes
- [ ] Exercise new RPCs and idempotency at database level, then remove test rows
- [ ] Add the documented TikTok scraper endpoints to the server-side adapter and put its base URL
      in admin-editable configuration; the uploaded README gives endpoint paths but only a
      placeholder deployment host, so the actual host remains pending
- [ ] Keep scraper authentication in secure server-side secret storage, never in a committed or
      client-readable `.env` value
- [ ] Continue app code phase-by-phase only after database checks pass; test each phase before
      moving to the next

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
- [ ] Blocked input: actual deployed scraper base URL and API key; continue with a server-side
      adapter and stub mode until the host/key are securely configured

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
