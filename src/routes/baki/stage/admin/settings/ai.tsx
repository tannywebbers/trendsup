import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminSettingsAI from "@/pages/admin/AdminSettingsAI";

export const Route = createFileRoute("/baki/stage/admin/settings/ai")({
  component: AdminSettingsAIConditional,
});

function AdminSettingsAIConditional() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isIndex = pathname === "/baki/stage/admin/settings/ai";

  return (
    <>
      {isIndex && <AdminSettingsAI />}
      {!isIndex && <Outlet />}
    </>
  );
}
