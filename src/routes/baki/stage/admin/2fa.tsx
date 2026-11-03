import { createFileRoute } from "@tanstack/react-router";
import Admin2FASettings from "@/pages/admin/Admin2FASettings";

export const Route = createFileRoute("/baki/stage/admin/2fa")({ 
  component: Admin2FASettings,
});
