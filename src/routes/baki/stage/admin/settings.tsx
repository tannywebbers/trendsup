import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminSettings from "@/pages/admin/AdminSettings";

export const Route = createFileRoute("/baki/stage/admin/settings")({
  component: AdminSettingsWithOutlet,
});

function AdminSettingsWithOutlet() {
  return (
    <>
      <AdminSettings />
      <Outlet />
    </>
  );
}
