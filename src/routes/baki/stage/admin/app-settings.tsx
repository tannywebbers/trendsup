import { createFileRoute } from "@tanstack/react-router";
import AdminAppSettings from "@/pages/admin/AdminAppSettings";

export const Route = createFileRoute("/baki/stage/admin/app-settings")({ 
  component: AdminAppSettings,
});
