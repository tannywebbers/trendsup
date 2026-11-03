import { createFileRoute } from "@tanstack/react-router";
import AdminSettingsPaystackPricing from "@/pages/admin/AdminSettingsPaystackPricing";

export const Route = createFileRoute("/baki/stage/admin/settings/paystack-pricing")({ 
  component: AdminSettingsPaystackPricing,
});
