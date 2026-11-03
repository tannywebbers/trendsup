import { createFileRoute } from "@tanstack/react-router";
import AdminAdsSettings from "@/pages/admin/AdminAdsSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/ads")({ 
  component: AdminAdsSettings,
});
