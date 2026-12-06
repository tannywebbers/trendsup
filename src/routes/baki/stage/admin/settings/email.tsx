import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminEmailMenu from "@/pages/admin/AdminEmailMenu";

export const Route = createFileRoute("/baki/stage/admin/settings/email")({
  component: AdminEmailMenuWithOutlet,
});

function AdminEmailMenuWithOutlet() {
  return (
    <>
      <AdminEmailMenu />
      <Outlet />
    </>
  );
}
