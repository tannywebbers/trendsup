import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminSettingsAI from "@/pages/admin/AdminSettingsAI";

export const Route = createFileRoute("/baki/stage/admin/settings/ai")({
  component: AdminSettingsAIWithOutlet,
});

function AdminSettingsAIWithOutlet() {
  return (
    <>
      <AdminSettingsAI />
      <Outlet />
    </>
  );
}
