import { createFileRoute } from "@tanstack/react-router";
import AdminEmailLogs from "@/pages/admin/AdminEmailLogs";

export const Route = createFileRoute("/baki/stage/admin/settings/email/logs")({ 
  component: AdminEmailLogs,
});
