import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import AdminLogin from "@/pages/admin/AdminLogin";

export const Route = createFileRoute("/baki/stage/admin/login")({
  head: () => pageHead('Admin sign in — TikSwap', "TikSwap admin area."),
  component: AdminLogin,
});
