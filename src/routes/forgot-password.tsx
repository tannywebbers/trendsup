import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import ForgotPassword from "@/pages/ForgotPassword";

export const Route = createFileRoute("/forgot-password")({
  head: () =>
    pageHead("Forgot password — TikSwap", "Request a password reset link for your TikSwap account."),
  component: ForgotPassword,
});
