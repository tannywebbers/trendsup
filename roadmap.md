# Import tannywebbers/trendup-clientside (TikSwap) into this project

User confirmed ownership/permission. Choices: **existing Supabase** (user connects it via Settings → External Supabase; env VITE_SUPABASE_* already wired in repo client), **full app** scope.

## Tasks
- [x] Download repo, inspect scope (185 TS files, 71 pages, ~50 admin pages)
- [ ] Copy src/pages, components, hooks, lib, context, assets, integrations into project (skip App.tsx, App.css)
- [ ] Install missing deps; pin react-day-picker v8, @hookform/resolvers v3, date-fns v3 to match repo code
- [ ] RR compat shim (src/lib/rr-compat.tsx): Link, NavLink, Navigate, Outlet, useParams, useLocation, useNavigate, useSearchParams; sed react-router-dom → @/lib/rr-compat
- [ ] Generate route files from App.tsx route table (dashboard layout w/ ProtectedRoute; admin layout w/ standalone bypass for login/verify-2fa/db; root notFound → pages/NotFound)
- [ ] Port index.css tokens to src/styles.css (hsl wrap, success/warning tokens, shadows, gradients, keyframes, utilities, typography plugin)
- [ ] Mount providers in __root.tsx (DBInitProvider, ThemeProvider, TooltipProvider, Toaster, Sonner, AuthProvider, LiveChat, PwaManifestUpdater); guard localStorage in supabase client for SSR
- [ ] Build + fix loop until clean
- [ ] Playwright check: landing renders, /login renders, dashboard redirects to login signed-out
- [ ] Report: user connects own Supabase in Settings → External Supabase

## Notes
- Repo supabase/functions already live in the user's Supabase project — not copied; app calls them via supabase.functions.invoke.
- vite-plugin-pwa skipped (not supported here); PwaManifestUpdater component kept.
- supabase/database/*.sql kept in repo only; user's DB already migrated.
