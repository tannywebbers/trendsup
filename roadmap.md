# Import tannywebbers/trendup-clientside (TikSwap) into this project

User confirmed ownership/permission. Backend: **user's existing (external) Supabase** — reachable directly from the sandbox via the DB password from the user's env file; app wired through .env.local.

## Tasks
- [x] Import source, deps, route files, theme, providers; build clean; typecheck clean
- [x] Playwright checks: landing renders, /login + admin login render, dashboard protected
- [x] Livechat diagnosis: UI calls 11 database functions; repo SQL only defines 3
- [x] Applied the adapted repair directly to the user's external Supabase (DB password auth;
      pasted access token was invalid): tables completed, all 11 RPCs live (profiles adapted to
      user_id + first_name/last_name/tiktok_username), RLS, realtime, support-attachments bucket.
      Verified end to end via DB-level customer/admin flow and a real browser session
      (login → dashboard → chat widget → message sent and persisted). Test rows deleted.
- [x] Frontend wired to the real project via .env.local (VITE_SUPABASE_URL + publishable key).
- [x] Cleanup: repo has no .sql files, no supabase/ or migrations directories; the Files copy of
      the repair SQL removed.
- [x] Nov 3 fixes: chat fits the screen on both ends (client widget responsive — fills small
      screens, capped on desktop; admin inbox full-bleed with mobile single-pane flow); tickets
      default to "pending" in the DB until an admin opens/claims them (support_tickets default,
      ensure/open/reply functions updated, existing unassigned tickets migrated); nav tab
      highlight corrected on both ends (section-prefix matching); app state persists (React
      Query staleTime 5 min / gcTime 30 min / no refetch-on-focus; chat widget open/minimized/
      draft kept in sessionStorage across reloads); forgot-password + reset-password flow added
      for both client and admin logins (/forgot-password, /reset-password).
- [ ] Password reset email delivery end to end — blocked on the user's Supabase SMTP config;
      the reset page, invalid-link state and both login links are verified in the browser.

## Notes
- Repo supabase/functions already live in the user's Supabase project — not copied.
- livechat RPCs expected by the UI: my_chat_summary, open_support_chat, open_support_ticket,
  get_support_ticket, mark_support_ticket_read, ensure_support_ticket, reply_support_ticket,
  end_support_chat, set_support_ticket_status, list_support_tickets, get_public_branding.
