import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import TermsOfService from "@/pages/TermsOfService";

export const Route = createFileRoute("/terms")({
  head: () => pageHead('Terms of Service — TikSwap', 'TikSwap terms of service.'),
  component: TermsOfService,
});
