import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import FAQs from "@/pages/FAQs";

export const Route = createFileRoute("/faqs")({
  head: () => pageHead('FAQs — TikSwap', 'Frequently asked questions about TikSwap.'),
  component: FAQs,
});
