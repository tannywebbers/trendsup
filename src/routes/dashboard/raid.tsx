import { createFileRoute } from "@tanstack/react-router";
import Raid from "@/pages/Raid";

export const Route = createFileRoute("/dashboard/raid")({
  component: Raid,
});
