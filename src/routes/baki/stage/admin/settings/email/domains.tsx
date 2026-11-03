import { createFileRoute } from "@tanstack/react-router";
import AdminEmailAllowedDomains from "@/pages/admin/AdminEmailAllowedDomains";

export const Route = createFileRoute("/baki/stage/admin/settings/email/domains")({ 
  component: AdminEmailAllowedDomains,
});
