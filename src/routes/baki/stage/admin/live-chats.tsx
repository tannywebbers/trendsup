import { createFileRoute } from "@tanstack/react-router";
import AdminLiveChats from "@/pages/admin/AdminLiveChats";

export const Route = createFileRoute("/baki/stage/admin/live-chats")({ 
  component: AdminLiveChats,
});
