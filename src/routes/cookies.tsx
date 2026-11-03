import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import CookiesPolicy from "@/pages/CookiesPolicy";

export const Route = createFileRoute("/cookies")({
  head: () => pageHead('Cookies Policy — TikSwap', 'TikSwap cookies policy.'),
  component: CookiesPolicy,
});
