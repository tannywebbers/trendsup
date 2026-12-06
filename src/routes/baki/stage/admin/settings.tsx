import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminSettings from "@/pages/admin/AdminSettings";

export const Route = createFileRoute("/baki/stage/admin/settings")({
  component: AdminSettingsConditional,
});

function AdminSettingsConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/settings";

  return (
    <>
      {isIndex && <AdminSettings />}
      {!isIndex && <Outlet />}
    </>
  );
}
