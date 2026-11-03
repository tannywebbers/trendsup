import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import AdminVerify2FA from "@/pages/admin/AdminVerify2FA";

export const Route = createFileRoute("/baki/stage/admin/verify-2fa")({
  head: () => pageHead('Two-factor verification — TikSwap', "TikSwap admin area."),
  component: AdminVerify2FA,
});
