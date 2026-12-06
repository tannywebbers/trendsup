import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminSettingsAppBranding from "@/pages/admin/AdminSettingsAppBranding";

export const Route = createFileRoute("/baki/stage/admin/settings/app-branding")({
  component: AdminSettingsAppBrandingWithOutlet,
});

function AdminSettingsAppBrandingWithOutlet() {
  return (
    <>
      <AdminSettingsAppBranding />
      <Outlet />
    </>
  );
}
