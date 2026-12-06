import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminUsers from "@/pages/admin/AdminUsers";

export const Route = createFileRoute("/baki/stage/admin/users")({
  component: AdminUsersWithOutlet,
});

function AdminUsersWithOutlet() {
  return (
    <>
      <AdminUsers />
      <Outlet />
    </>
  );
}
