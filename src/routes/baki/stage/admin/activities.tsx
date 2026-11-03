import { createFileRoute } from "@tanstack/react-router";
import AdminActivities from "@/pages/admin/AdminActivities";

export const Route = createFileRoute("/baki/stage/admin/activities")({ 
  component: AdminActivities,
});
