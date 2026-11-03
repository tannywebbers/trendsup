import { createFileRoute } from "@tanstack/react-router";
import AdminAnalytics from "@/pages/admin/AdminAnalytics";

export const Route = createFileRoute("/baki/stage/admin/analytics")({ 
  component: AdminAnalytics,
});
