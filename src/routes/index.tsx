import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import Index from "@/pages/Index";

export const Route = createFileRoute("/")({
  head: () => pageHead('TikSwap — Grow Your TikTok Engagement', 'Complete tasks, earn Tik Points, and boost your TikTok presence with TikSwap.'),
  component: Index,
});
