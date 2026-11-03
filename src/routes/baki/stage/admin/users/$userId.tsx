import { createFileRoute } from "@tanstack/react-router";
import AdminUserDetail from "@/pages/admin/AdminUserDetail";

export const Route = createFileRoute("/baki/stage/admin/users/$userId")({ 
  component: AdminUserDetail,
});
