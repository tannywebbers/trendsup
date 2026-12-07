import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminAdsSettings from "@/pages/admin/AdminAdsSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/ads")({
  component: AdminAdsSettingsConditional,
});

function AdminAdsSettingsConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/settings/ads";

  return (
    <>
      {isIndex && <AdminAdsSettings />}
      {!isIndex && <Outlet />}
    </>
  );
}
