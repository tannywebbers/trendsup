// Server-only Supabase admin client factory.
// Route files and server functions load this lazily INSIDE handlers —
// never import it at module scope of a client-reachable file.
import { createClient } from "@supabase/supabase-js";

export function getSupabaseAdmin() {
  const url =
    process.env["TRENDUP_SUPABASE_URL"] ??
    process.env["SUPABASE_URL"] ??
    process.env["VITE_SUPABASE_URL"];
  // Prefer a locally provided service key; fall back to the stored opaque
  // secret key (sb_secret_…) used in the published app.
  const key =
    process.env["SUPABASE_SECRET_KEY"] ??
    process.env["SUPABASE_SERVICE_ROLE_KEY"] ??
    process.env["TRENDUP_SUPABASE_SECRET_KEY"];
  if (!url || !key) {
    throw new Error("server_not_configured");
  }
  return createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false, storage: undefined },
  });
}

export function getSupabasePublishable() {
  const url =
    process.env["TRENDUP_SUPABASE_URL"] ??
    process.env["SUPABASE_URL"] ??
    process.env["VITE_SUPABASE_URL"];
  const key =
    process.env["SUPABASE_PUBLISHABLE_KEY"] ??
    process.env["SUPABASE_ANON_KEY"] ??
    process.env["VITE_SUPABASE_PUBLISHABLE_KEY"];
  if (!url || !key) {
    throw new Error("server_not_configured");
  }
  return createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false, storage: undefined },
  });
}
