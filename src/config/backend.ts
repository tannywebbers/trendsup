/**
 * Public backend connection values, committed so the app works even when the
 * environment file is lost. These are PUBLIC by design (publishable key +
 * project URL) — no service secrets belong here. Private values are read from
 * process.env inside server handlers only.
 */
export const SUPABASE_URL = "https://ayvkwgahkjwtiizyfdrl.supabase.co";
export const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_ZdN2KNYrqQW8f353Sh5wHg_ofTU9kGy";
export const SUPABASE_PROJECT_ID = "ayvkwgahkjwtiizyfdrl";

/** Effective values: real .env / build-time values win over the committed defaults. */
export const BACKEND_URL = import.meta.env.VITE_SUPABASE_URL ?? SUPABASE_URL;
export const BACKEND_PUBLISHABLE_KEY =
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ?? SUPABASE_PUBLISHABLE_KEY;
export const BACKEND_PROJECT_ID =
  import.meta.env.VITE_SUPABASE_PROJECT_ID ?? SUPABASE_PROJECT_ID;
