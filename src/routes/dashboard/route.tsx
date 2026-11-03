import { createFileRoute } from "@tanstack/react-router";
import { ProtectedRoute } from "@/components/ProtectedRoute";
import { DashboardLayout } from "@/pages/Dashboard";

export const Route = createFileRoute("/dashboard")({
  head: () => ({ title: "Dashboard — TikSwap", meta: [{ name: "robots", content: "noindex" }] }),
  component: () => (
    <ProtectedRoute blockAdmins>
      <DashboardLayout />
    </ProtectedRoute>
  ),
});
