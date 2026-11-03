import { createFileRoute } from "@tanstack/react-router";
import AdminBroadcast from "@/pages/admin/AdminBroadcast";

export const Route = createFileRoute("/baki/stage/admin/communications/broadcast")({ 
  component: AdminBroadcast,
});
