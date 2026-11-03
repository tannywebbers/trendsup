import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import ResetPassword from "@/pages/ResetPassword";

export const Route = createFileRoute("/reset-password")({
  head: () =>
    pageHead("Reset password — TikSwap", "Set a new password for your TikSwap account."),
  component: ResetPassword,
});
