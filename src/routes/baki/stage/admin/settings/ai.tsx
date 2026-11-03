import { createFileRoute } from "@tanstack/react-router";
import AdminSettingsAI from "@/pages/admin/AdminSettingsAI";

export const Route = createFileRoute("/baki/stage/admin/settings/ai")({ 
  component: AdminSettingsAI,
});
