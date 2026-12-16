// Server-only client for the trendup-scraper TikTok API.
//
// Configured via env (server-side only, never exposed to the client):
//   TRENDUP_SCRAPER_URL      base URL of the hosted scraper, e.g. https://…
//   TRENDUP_SCRAPER_API_KEY  X-API-Key credential (TU-…)
//
// When either is missing the client reports `configured: false` and callers
// fall back to the manual pending-submission flow.

export interface VideoStats {
  like_count: number | null;
  comment_count: number | null;
  view_count: number | null;
  share_count: number | null;
  reshare_count: number | null;
  save_count: number | null;
  author_username: string | null;
  author_follower_count: number | null;
  cover_url: string | null;
}

export interface ScrapedComment {
  comment_id: string;
  username: string;
  nickname: string;
  text: string;
  create_time: number;
}

export class ScraperError extends Error {
  code: string;
  status: number;
  constructor(code: string, status = 502) {
    super(code);
    this.code = code;
    this.status = status;
  }
}

function config() {
  const url = (process.env["TRENDUP_SCRAPER_URL"] ?? "").trim().replace(/\/+$/, "");
  const key = (process.env["TRENDUP_SCRAPER_API_KEY"] ?? "").trim();
  return { url, key, configured: Boolean(url && key) };
}

export function scraperConfigured(): boolean {
  return config().configured;
}

async function postJson(path: string, body: unknown): Promise<any> {
  const { url, key, configured } = config();
  if (!configured) throw new ScraperError("scraper_not_configured", 503);

  const controller = new AbortController();
  // Real TikTok scrapes take 50-105s (browser SSR + retries); 45s was too tight.
  const timer = setTimeout(() => controller.abort(), 180000);
  let res: Response;
  try {
    res = await fetch(`${url}${path}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-API-Key": key,
        "X-Scraper-Type": "tiktok",
      },
      body: JSON.stringify(body),
      signal: controller.signal,
    });
  } catch {
    throw new ScraperError("scraper_unreachable");
  } finally {
    clearTimeout(timer);
  }

  const payload = await res.json().catch(() => null);
  if (!res.ok || !payload || payload.success === false) {
    const code = payload?.error?.code ?? `scraper_http_${res.status}`;
    throw new ScraperError(String(code), res.status >= 400 && res.status < 500 ? res.status : 502);
  }
  return payload;
}

function num(v: unknown): number | null {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string" && v.trim() !== "" && Number.isFinite(Number(v))) return Number(v);
  return null;
}

export async function fetchVideoStats(videoUrl: string): Promise<VideoStats> {
  const payload = await postJson("/tiktok/video/stats", { url: videoUrl });
  const video = payload?.video ?? {};
  const stats = video?.stats ?? {};
  const authorStats = video?.author_stats ?? {};
  return {
    like_count: num(stats.like_count),
    comment_count: num(stats.comment_count),
    view_count: num(stats.view_count),
    share_count: num(stats.share_count),
    reshare_count: num(stats.reshare_count),
    save_count: num(stats.save_count),
    author_username: typeof video.username === "string" && video.username ? video.username : null,
    author_follower_count: num(authorStats.follower_count),
    cover_url: typeof video.cover_url === "string" && video.cover_url ? video.cover_url : null,
  };
}

export async function fetchComments(videoUrl: string): Promise<ScrapedComment[]> {
  const payload = await postJson("/tiktok/comments", { url: videoUrl });
  const comments = Array.isArray(payload?.comments) ? payload.comments : [];
  return comments.map((c: any) => ({
    comment_id: String(c?.comment_id ?? ""),
    username: String(c?.username ?? ""),
    nickname: String(c?.nickname ?? ""),
    text: String(c?.text ?? ""),
    create_time: num(c?.create_time) ?? 0,
  }));
}

export async function fetchUserAvatar(username: string): Promise<string | null> {
  const payload = await postJson("/tiktok/user/profile", { username });
  const avatar = payload?.profile?.avatar_url;
  return typeof avatar === "string" && avatar ? avatar : null;
}

export function normalizeUsername(u: unknown): string {
  return String(u ?? "").trim().replace(/^@/, "").toLowerCase();
}
