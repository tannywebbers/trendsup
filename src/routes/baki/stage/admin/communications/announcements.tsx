import { createFileRoute } from "@tanstack/react-router";
import AdminAnnouncements from "@/pages/admin/AdminAnnouncements";

export const Route = createFileRoute("/baki/stage/admin/communications/announcements")({ 
  component: AdminAnnouncements,
});
