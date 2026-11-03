import { createFileRoute } from "@tanstack/react-router";
import AdminModerators from "@/pages/admin/AdminModerators";

export const Route = createFileRoute("/baki/stage/admin/moderators")({ 
  component: AdminModerators,
});
