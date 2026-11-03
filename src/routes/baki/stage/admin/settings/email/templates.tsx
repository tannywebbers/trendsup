import { createFileRoute } from "@tanstack/react-router";
import AdminEmailTemplates from "@/pages/admin/AdminEmailTemplates";

export const Route = createFileRoute("/baki/stage/admin/settings/email/templates")({ 
  component: AdminEmailTemplates,
});
