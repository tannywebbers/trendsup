# TikSwap (TrendUp) — working roadmap

Backend: **user's own external Supabase**, reachable from the sandbox via the DB password in the
user-uploaded env file; app connects through `.env.local` (recreate it from the uploaded file if
the preview loses its connection — this has happened twice).

## Earlier import (complete)
- [x] Full TikSwap import (185 TS files, 71 pages), TanStack Router via `src/lib/rr-compat.tsx`
- [x] Livechat database repaired directly in the user's DB; verified end to end
- [x] Nov 3 fixes: chat fit both ends, tickets default "pending", tab highlight, state
      persistence, forgot/reset password pages, React Query caching defaults

## Current batch (Nov 4)
- [x] Preview unresponsive/laggy — cause: dev server down with `.env.local` missing again;
      env restored, server restarted, dashboard verified calm (no long tasks, no request storm)
- [x] Passwords: testuser@gmail.com → testuser2026, admin@trendup.com → Admin2026 (set in DB)
- [ ] Email system through the admin-panel SMTP config:
      - [ ] Server email service (Brevo/SendGrid/Resend/Mailgun HTTP APIs; edge-compatible),
            template rendering from `email_templates`, delivery logging to `email_deliveries`
      - [ ] Public routes: password-reset request/confirm (code-based, via their SMTP)
      - [ ] Admin routes: admin-reset-password, send-bulk-email (replace missing edge functions)
      - [ ] Rewire ForgotPassword/ResetPassword to the code flow (link fallback when no SMTP),
            AdminUserDetail + AdminEmailCampaigns to the new admin routes
- [ ] `AGENTS.md` build protocol: plan → todos → implement + test each → database first
- [ ] `/database` schema snapshot (tables, functions, triggers, RLS) + update rule
- [ ] Cleanup check: no stray SQL files anywhere in the repo or Files

## Notes
- Repo supabase/functions already live in the user's Supabase project. Deployed there:
  send-verification-email, verify-screenshot, totp-verify, totp-setup, admin-login, test-smtp,
  paystack-initialize, paystack-verify, create-moderator. Missing: admin-reset-password,
  send-bulk-email → now implemented as app server routes.
- Access token in the uploaded env file is rejected by the Supabase management API (401), so no
  edge functions can be deployed from here; app server routes are used instead.
- smtp_config row exists but is disabled with no API key — the user must fill Admin → Email & SMTP
  before any email (verification, password reset, campaigns) can actually send.
- Supabase Auth itself still sends its own default emails; the user can disable email
  confirmations in the Supabase dashboard (app verifies signups via OTP) — user-side step.
