import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminAdsSettings from "@/pages/admin/AdminAdsSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/ads")({
  component: AdminAdsSettingsWithOutlet,
});

function AdminAdsSettingsWithOutlet() {
  return (
    <>
      <AdminAdsSettings />
      <Outlet />
    </>
  );
}
