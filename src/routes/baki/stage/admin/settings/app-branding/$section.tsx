import { createFileRoute } from "@tanstack/react-router";
import AdminSettingsBrandingSection from "@/pages/admin/AdminSettingsBrandingSection";

export const Route = createFileRoute("/baki/stage/admin/settings/app-branding/$section")({ 
  component: AdminSettingsBrandingSection,
});
