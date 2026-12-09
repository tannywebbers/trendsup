import { createFileRoute } from "@tanstack/react-router";
import AdminEmailMenu from "@/pages/admin/AdminEmailMenu";

export const Route = createFileRoute("/baki/stage/admin/settings/email/")({
  component: AdminEmailMenu,
});
