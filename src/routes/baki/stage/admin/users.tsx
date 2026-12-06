import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminUsers from "@/pages/admin/AdminUsers";

export const Route = createFileRoute("/baki/stage/admin/users")({
  component: AdminUsersConditional,
});

function AdminUsersConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/users";

  return (
    <>
      {isIndex && <AdminUsers />}
      {!isIndex && <Outlet />}
    </>
  );
}
