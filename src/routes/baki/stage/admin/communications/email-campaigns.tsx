import { createFileRoute } from "@tanstack/react-router";
import AdminEmailCampaigns from "@/pages/admin/AdminEmailCampaigns";

export const Route = createFileRoute("/baki/stage/admin/communications/email-campaigns")({ 
  component: AdminEmailCampaigns,
});
