import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminCommunications from "@/pages/admin/AdminCommunications";

export const Route = createFileRoute("/baki/stage/admin/communications")({
  component: AdminCommunicationsConditional,
});

function AdminCommunicationsConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/communications";

  return (
    <>
      {isIndex && <AdminCommunications />}
      {!isIndex && <Outlet />}
    </>
  );
}
