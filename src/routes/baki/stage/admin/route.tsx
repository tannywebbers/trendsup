import { createFileRoute, Outlet, useRouterState } from "@tanstack/react-router";
import AdminLayout from "@/pages/admin/AdminLayout";

const STANDALONE = [
  "/baki/stage/admin/login",
  "/baki/stage/admin/verify-2fa",
  "/baki/stage/admin/db",
];

export const Route = createFileRoute("/baki/stage/admin")({
  head: () => ({ title: "Admin — TikSwap", meta: [{ name: "robots", content: "noindex" }] }),
  component: AdminGate,
});

function AdminGate() {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  if (STANDALONE.includes(pathname)) return <Outlet />;
  return <AdminLayout />;
}
