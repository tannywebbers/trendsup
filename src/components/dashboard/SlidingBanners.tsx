import { useState, useEffect, useCallback } from "react";
import { Megaphone, ChevronLeft, ChevronRight } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";

interface SlidingBanner {
  id: string;
  message: string | null;
  image_url: string | null;
  link_url: string | null;
  is_active: boolean;
}

export function SlidingBanners() {
  const [banners, setBanners] = useState<SlidingBanner[]>([]);
  const [index, setIndex] = useState(0);
  const [paused, setPaused] = useState(false);

  useEffect(() => {
    let live = true;
    const load = async () => {
      const withImages = await (supabase as any)
        .from("sliding_banners")
        .select("id, message, image_url, link_url, is_active")
        .eq("is_active", true)
        .order("created_at", { ascending: false })
        .limit(50);
      let data = withImages.data as SlidingBanner[] | null;
      if (withImages.error) {
        const legacy = await (supabase as any)
          .from("sliding_banners")
          .select("id, message, is_active")
          .eq("is_active", true)
          .order("created_at", { ascending: false })
          .limit(50);
        data = ((legacy.data as any[]) || []).map((b) => ({ ...b, image_url: null, link_url: null }));
      }
      if (live) setBanners(data || []);
    };
    load();

    const channel = supabase
      .channel("sliding-banners")
      .on("postgres_changes", { event: "*", schema: "public", table: "sliding_banners" }, load)
      .subscribe();

    return () => {
      live = false;
      supabase.removeChannel(channel);
    };
  }, []);

  const imageBanners = banners.filter((b) => b.image_url);
  const textBanners = banners.filter((b) => !b.image_url && b.message);
  const activeIndex = imageBanners.length > 0 ? index % imageBanners.length : 0;

  const goTo = useCallback(
    (next: number) => {
      if (imageBanners.length === 0) return;
      setIndex(((next % imageBanners.length) + imageBanners.length) % imageBanners.length);
    },
    [imageBanners.length]
  );

  useEffect(() => {
    if (imageBanners.length < 2 || paused) return;
    const timer = setInterval(() => {
      setIndex((i) => (i + 1) % imageBanners.length);
    }, 4500);
    return () => clearInterval(timer);
  }, [imageBanners.length, paused]);

  const marqueeItems = textBanners.length > 0 ? [...textBanners, ...textBanners] : [];

  return (
    <div className="w-full mb-4 space-y-3">
      {imageBanners.length > 0 && (
        <div
          className="relative w-full overflow-hidden rounded-xl border border-border bg-card aspect-[21/9] max-h-56"
          onMouseEnter={() => setPaused(true)}
          onMouseLeave={() => setPaused(false)}
        >
          <div
            className="flex h-full transition-transform duration-700 ease-out"
            style={{ transform: `translateX(-${activeIndex * 100}%)` }}
          >
            {imageBanners.map((banner) =>
              banner.link_url ? (
                <a
                  key={banner.id}
                  href={banner.link_url}
                  target="_blank"
                  rel="noopener noreferrer"
                  data-track="Raid banner slide"
                  className="block min-w-full h-full"
                  aria-label="Open banner link in a new tab"
                >
                  <img src={banner.image_url as string} alt="Promotion banner" className="h-full w-full object-cover" />
                </a>
              ) : (
                <div key={banner.id} className="min-w-full h-full">
                  <img src={banner.image_url as string} alt="Promotion banner" className="h-full w-full object-cover" />
                </div>
              )
            )}
          </div>

          {imageBanners.length > 1 && (
            <>
              <button
                type="button"
                aria-label="Previous banner"
                onClick={() => goTo(activeIndex - 1)}
                className="absolute left-2 top-1/2 -translate-y-1/2 flex h-8 w-8 items-center justify-center rounded-full bg-black/45 text-white backdrop-blur-sm transition hover:bg-black/65"
              >
                <ChevronLeft className="w-5 h-5" />
              </button>
              <button
                type="button"
                aria-label="Next banner"
                onClick={() => goTo(activeIndex + 1)}
                className="absolute right-2 top-1/2 -translate-y-1/2 flex h-8 w-8 items-center justify-center rounded-full bg-black/45 text-white backdrop-blur-sm transition hover:bg-black/65"
              >
                <ChevronRight className="w-5 h-5" />
              </button>
              <div className="absolute bottom-2 left-1/2 flex -translate-x-1/2 gap-1.5">
                {imageBanners.map((banner, i) => (
                  <button
                    key={banner.id}
                    type="button"
                    aria-label={`Show banner ${i + 1}`}
                    onClick={() => goTo(i)}
                    className={`h-2 rounded-full transition-all ${i === activeIndex ? "w-5 bg-white" : "w-2 bg-white/50 hover:bg-white/80"}`}
                  />
                ))}
              </div>
            </>
          )}
        </div>
      )}

      {textBanners.length > 0 && (
        <div className="w-full rounded-xl border border-border bg-card overflow-hidden">
          <div className="flex items-center gap-2 px-4 py-2 overflow-hidden">
            <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-primary-foreground bg-gradient-to-r from-primary to-accent rounded-lg px-2.5 py-1 shrink-0">
              <Megaphone className="w-3.5 h-3.5" />
              Announcement
            </span>
            <div className="relative flex-1 overflow-hidden whitespace-nowrap">
              <div className="flex w-max animate-marquee gap-12">
                {marqueeItems.map((banner, i) => (
                  <span key={`${banner.id}-${i}`} className="text-sm font-medium text-foreground whitespace-nowrap">
                    <span className="text-primary mr-2">•</span>
                    {banner.message}
                  </span>
                ))}
              </div>
            </div>
          </div>
        </div>
      )}

      {imageBanners.length === 0 && textBanners.length === 0 && (
        <div className="w-full rounded-xl border border-border bg-card overflow-hidden">
          <div className="flex items-center gap-2 px-4 py-2 text-xs text-muted-foreground">
            <Megaphone className="w-3.5 h-3.5 shrink-0" />
            Raid announcements will appear here once the admin adds them.
          </div>
        </div>
      )}
    </div>
  );
}
