import { createFileRoute, Outlet } from "@tanstack/react-router";
import AdminCommunications from "@/pages/admin/AdminCommunications";

export const Route = createFileRoute("/baki/stage/admin/communications")({
  component: AdminCommunicationsWithOutlet,
});

function AdminCommunicationsWithOutlet() {
  return (
    <>
      <AdminCommunications />
      <Outlet />
    </>
  );
}
