import { createFileRoute } from "@tanstack/react-router";
import Referrals from "@/pages/Referrals";

export const Route = createFileRoute("/dashboard/referrals")({
  component: Referrals,
});
