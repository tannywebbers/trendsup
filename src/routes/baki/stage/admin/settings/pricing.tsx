import { createFileRoute } from "@tanstack/react-router";
import AdminSettingsPricing from "@/pages/admin/AdminSettingsPricing";

export const Route = createFileRoute("/baki/stage/admin/settings/pricing")({ 
  component: AdminSettingsPricing,
});
