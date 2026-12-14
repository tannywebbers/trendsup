import { useEffect, useRef } from "react";
import { useRouterState } from "@tanstack/react-router";
import { trackEvent, trackAdClick } from "@/lib/analytics";

/**
 * Global analytics: one page_view per route change, plus delegated tracking
 * for link/button clicks and clicks inside ad containers (data-ad-type).
 */
export function AnalyticsTracker() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const lastPath = useRef<string | null>(null);

  useEffect(() => {
    if (!pathname || pathname === lastPath.current) return;
    lastPath.current = pathname;
    trackEvent("page_view", { path: pathname });
  }, [pathname]);

  useEffect(() => {
    const onClick = (e: MouseEvent) => {
      const target = e.target as HTMLElement | null;
      if (!target || typeof target.closest !== "function") return;

      const adContainer = target.closest<HTMLElement>("[data-ad-type]");
      if (adContainer) {
        trackAdClick(adContainer.dataset.adType || "unknown");
        return;
      }

      const el = target.closest<HTMLElement>("a, button, [data-track]");
      if (!el) return;
      const label = (
        el.getAttribute("data-track") ||
        el.getAttribute("aria-label") ||
        el.textContent ||
        ""
      )
        .trim()
        .replace(/\s+/g, " ")
        .slice(0, 80);
      const href = el instanceof HTMLAnchorElement ? el.href : undefined;
      trackEvent("click", { metadata: { label, href } });
    };
    document.addEventListener("click", onClick);
    return () => document.removeEventListener("click", onClick);
  }, []);

  return null;
}
