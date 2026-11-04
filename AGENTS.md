<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.
<!-- LOVABLE:END -->

# Build protocol (the AI must follow this on every task)

## 0. Before building — always check these first
1. Read `roadmap.md` and this file. Read the schema snapshot in `database/`
   (see below) before touching data flows.
2. Confirm the preview backend connection: `/dev-server/.env.local` must exist
   with `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`,
   `VITE_SUPABASE_PROJECT_ID`. If the preview is down or logins fail with
   `Missing VITE_SUPABASE_URL`, recreate `.env.local` from the user's uploaded
   env file and restart the dev server. This file has gone missing repeatedly —
   check it whenever the preview misbehaves.
3. Never re-add `react-router-dom`; routing goes through `src/lib/rr-compat.tsx`.

## 1. Plan before code
Write the plan into `roadmap.md` as a task list BEFORE making changes. No
edits happen without a plan first.

## 2. Todo → implement → test → next
Break the plan into small todos. For each todo, in order:
- implement it,
- test it (database-level check, targeted script, or browser check as fits),
- only then move to the next todo.
A change is not done because it compiles — it is done when its test passes.

## 3. Database first
Create or change the database (tables, functions, triggers, policies) BEFORE
writing the app code that uses it. Apply changes directly to the connected
database (psql from the sandbox). Do not leave `.sql` files in the repository,
and do not create local `supabase/` or `migrations/` folders — the connected
project is the source of truth.

## 4. Keep the schema snapshot current
After EVERY database migration, regenerate `database/schema.sql` (tables,
functions, triggers, RLS policies, grants) so it always mirrors the live
database. See `database/README.md` for the exact command. A migration that
leaves the snapshot stale is an incomplete task.

## 5. Verify before reporting
- Check the build log (`/tmp/observability/build-errors.log`) after edits.
- Run typecheck (`bunx tsgo --noEmit`) and any tests touching changed behavior.
- Exercise the central flow in the browser for user-facing changes before
  claiming completion; name anything you did not verify.

## Project facts
- Backend: the user's own external Supabase project (connected via DB
  password; the management access token has been invalid — edge functions
  cannot be deployed from here; use app server routes under
  `src/routes/api/public/` for privileged logic instead).
- Passwords and secrets the user rotates; never commit them.
- Live chat support tickets default to status `pending` until an admin opens
  or claims them (`open_support_ticket` / `reply_support_ticket` set `open`).
