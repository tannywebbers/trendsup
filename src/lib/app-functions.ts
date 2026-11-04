import { supabase } from "@/integrations/supabase/client";

/**
 * Call an app server route (e.g. /api/public/admin/reset-password) with the
 * signed-in user's bearer token. Routes under /api/public/* verify the caller
 * themselves (role checks inside the handler).
 */
export async function callAppFunction<T = Record<string, unknown>>(
  path: string,
  body: unknown
): Promise<T> {
  const { data } = await supabase.auth.getSession();
  const token = data.session?.access_token;
  const res = await fetch(path, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify(body),
  });
  const json = (await res.json().catch(() => ({}))) as Record<string, unknown>;
  if (!res.ok) {
    throw new Error(
      (json.error as string) || `Request failed (${res.status})`
    );
  }
  return json as T;
}
