import { createFileRoute } from "@tanstack/react-router";
import AdminEmailConfig from "@/pages/admin/AdminEmailConfig";

export const Route = createFileRoute("/baki/stage/admin/settings/email/smtp")({ 
  component: AdminEmailConfig,
});
