// This file was imported from tannywebbers/trendup-clientside and adapted for
// SSR: `localStorage` is only touched in the browser.
import { createClient } from '@supabase/supabase-js';
import type { Database } from './types';

// Fallbacks keep the app from crashing before the Supabase project is
// connected (Settings → External Supabase sets the real values).
const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL ?? "https://placeholder.supabase.co";
const SUPABASE_PUBLISHABLE_KEY =
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ?? "placeholder-anon-key";

// Import the supabase client like this:
// import { supabase } from "@/integrations/supabase/client";

export const supabase = createClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    storage: typeof window !== 'undefined' ? localStorage : undefined,
    persistSession: true,
    autoRefreshToken: true,
  },
});
