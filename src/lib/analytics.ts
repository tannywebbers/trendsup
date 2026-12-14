import { supabase } from "@/integrations/supabase/client";

export type AnalyticsEventType =
  | "page_view"
  | "login"
  | "signup"
  | "click"
  | "ad_impression"
  | "ad_click";

const SESSION_KEY = "tu-session-id";

export function getSessionId(): string | null {
  if (typeof window === "undefined") return null;
  try {
    let id = window.sessionStorage.getItem(SESSION_KEY);
    if (!id) {
      id =
        typeof crypto !== "undefined" && "randomUUID" in crypto
          ? crypto.randomUUID()
          : `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;
      window.sessionStorage.setItem(SESSION_KEY, id);
    }
    return id;
  } catch {
    return null;
  }
}

interface TrackOptions {
  path?: string;
  adType?: string;
  provider?: string;
  userId?: string | null;
  metadata?: Record<string, unknown>;
}

/**
 * Fire-and-forget analytics insert. Never throws and never blocks the caller:
 * if the analytics_events table does not exist yet (migration not applied)
 * the insert simply fails silently.
 */
export function trackEvent(type: AnalyticsEventType, opts: TrackOptions = {}): void {
  if (typeof window === "undefined") return;
  const insert = async () => {
    let userId = opts.userId ?? null;
    if (!userId) {
      try {
        const { data } = await supabase.auth.getSession();
        userId = data.session?.user?.id ?? null;
      } catch {
        userId = null;
      }
    }
    await (supabase as any).from("analytics_events").insert({
      event_type: type,
      user_id: userId,
      path: opts.path ?? window.location.pathname,
      ad_type: opts.adType ?? null,
      provider: opts.provider ?? null,
      session_id: getSessionId(),
      referrer: document.referrer || null,
      user_agent: navigator.userAgent || null,
      metadata: opts.metadata ?? {},
    });
  };
  void insert().catch(() => {});
}

export function trackAdImpression(adType: string, provider?: string | null): void {
  trackEvent("ad_impression", { adType, provider: provider ?? undefined });
}

export function trackAdClick(adType: string, provider?: string | null): void {
  trackEvent("ad_click", { adType, provider: provider ?? undefined });
}
