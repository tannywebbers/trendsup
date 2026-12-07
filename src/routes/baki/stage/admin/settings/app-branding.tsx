import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminSettingsAppBranding from "@/pages/admin/AdminSettingsAppBranding";

export const Route = createFileRoute("/baki/stage/admin/settings/app-branding")({
  component: AdminSettingsAppBrandingConditional,
});

function AdminSettingsAppBrandingConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/settings/app-branding";

  return (
    <>
      {isIndex && <AdminSettingsAppBranding />}
      {!isIndex && <Outlet />}
    </>
  );
}
