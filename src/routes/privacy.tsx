import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import PrivacyPolicy from "@/pages/PrivacyPolicy";

export const Route = createFileRoute("/privacy")({
  head: () => pageHead('Privacy Policy — TikSwap', 'How TikSwap handles your data.'),
  component: PrivacyPolicy,
});
