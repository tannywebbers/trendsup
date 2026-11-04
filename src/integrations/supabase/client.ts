// This file was imported from tannywebbers/trendup-clientside and adapted for
// SSR: `localStorage` is only touched in the browser.
import { createClient } from '@supabase/supabase-js';
import type { Database } from './types';
import { BACKEND_URL, BACKEND_PUBLISHABLE_KEY } from '@/config/backend';

// The committed backend config keeps the app connected even when the env file
// is lost; real build-time env values still win.
const SUPABASE_URL = BACKEND_URL;
const SUPABASE_PUBLISHABLE_KEY = BACKEND_PUBLISHABLE_KEY;

// Import the supabase client like this:
// import { supabase } from "@/integrations/supabase/client";

export const supabase = createClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    storage: typeof window !== 'undefined' ? localStorage : undefined,
    persistSession: true,
    autoRefreshToken: true,
  },
});
