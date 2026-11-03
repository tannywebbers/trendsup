import { createFileRoute } from "@tanstack/react-router";
import AdminAIConfig from "@/pages/admin/AdminAIConfig";

export const Route = createFileRoute("/baki/stage/admin/settings/ai/config")({ 
  component: AdminAIConfig,
});
