import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import Register from "@/pages/Register";

export const Route = createFileRoute("/register")({
  head: () => pageHead('Create account — TikSwap', 'Create your TikSwap account and start earning.'),
  component: Register,
});
