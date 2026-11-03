# Import tannywebbers/trendup-clientside (TikSwap) into this project

User confirmed ownership/permission. Backend: **user's existing (external) Supabase** — connected by the user in Settings → General → External Supabase → Connect; not yet connected.

## Tasks
- [x] Import source, deps, route files, theme, providers; build clean; typecheck clean
- [x] Playwright checks: landing renders, /login + admin login render, dashboard protected
- [x] Livechat diagnosis: UI calls 11 database functions; repo SQL only defines 3
      (open_support_chat, ensure_support_ticket, get_public_branding). Repair script
      written to /mnt/documents/livechat-database-fix.sql (tables, 10 RPCs, RLS,
      realtime publication, support-attachments bucket + storage policies).
- [ ] User connects external Supabase in Settings → General → External Supabase → Connect
- [ ] Apply livechat-database-fix.sql to the connected database, then verify chat
      end-to-end (customer send/receive + admin inbox reply)

## Notes
- Repo supabase/functions already live in the user's Supabase project — not copied.
- livechat RPCs expected by the UI: my_chat_summary, open_support_chat, open_support_ticket,
  get_support_ticket, mark_support_ticket_read, ensure_support_ticket, reply_support_ticket,
  end_support_chat, set_support_ticket_status, list_support_tickets, get_public_branding.
