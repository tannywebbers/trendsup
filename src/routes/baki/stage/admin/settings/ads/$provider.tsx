import { createFileRoute } from "@tanstack/react-router";
import AdminAdsProviderConfig from "@/pages/admin/AdminAdsProviderConfig";

export const Route = createFileRoute("/baki/stage/admin/settings/ads/$provider")({ 
  component: AdminAdsProviderConfig,
});
