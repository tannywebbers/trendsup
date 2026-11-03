import { createFileRoute } from "@tanstack/react-router";
import AdminRaid from "@/pages/admin/AdminRaid";

export const Route = createFileRoute("/baki/stage/admin/raid")({ 
  component: AdminRaid,
});
