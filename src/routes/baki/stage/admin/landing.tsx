import { createFileRoute } from "@tanstack/react-router";
import AdminLandingCMS from "@/pages/admin/AdminLandingCMS";

export const Route = createFileRoute("/baki/stage/admin/landing")({ 
  component: AdminLandingCMS,
});
