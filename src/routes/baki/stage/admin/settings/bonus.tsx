import { createFileRoute } from "@tanstack/react-router";
import AdminBonusSettings from "@/pages/admin/AdminBonusSettings";

export const Route = createFileRoute("/baki/stage/admin/settings/bonus")({ 
  component: AdminBonusSettings,
});
