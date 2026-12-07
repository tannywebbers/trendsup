import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminEmailMenu from "@/pages/admin/AdminEmailMenu";

export const Route = createFileRoute("/baki/stage/admin/settings/email")({
  component: AdminEmailMenuConditional,
});

function AdminEmailMenuConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/settings/email";

  return (
    <>
      {isIndex && <AdminEmailMenu />}
      {!isIndex && <Outlet />}
    </>
  );
}
