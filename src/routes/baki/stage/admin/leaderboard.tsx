import { createFileRoute } from "@tanstack/react-router";
import AdminLeaderboard from "@/pages/admin/AdminLeaderboard";

export const Route = createFileRoute("/baki/stage/admin/leaderboard")({ 
  component: AdminLeaderboard,
});
