import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import Login from "@/pages/Login";

export const Route = createFileRoute("/login")({
  head: () => pageHead('Sign in — TikSwap', 'Sign in to your TikSwap account.'),
  component: Login,
});
