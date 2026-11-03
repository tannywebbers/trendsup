import { createFileRoute } from "@tanstack/react-router";
import AdminMaintenanceSettings from "@/pages/admin/AdminMaintenanceSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/app-branding/maintenance")({ 
  component: AdminMaintenanceSettings,
});
