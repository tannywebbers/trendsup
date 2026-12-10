import { createFileRoute, Outlet } from "@tanstack/react-router";

export const Route = createFileRoute("/baki/stage/admin/settings/ai")({
  component: () => <Outlet />,
});
