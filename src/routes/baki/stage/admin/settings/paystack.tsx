import { createFileRoute } from "@tanstack/react-router";
import AdminPaystackSettings from "@/pages/admin/AdminPaystackSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/paystack")({ 
  component: AdminPaystackSettings,
});
