import { createFileRoute } from "@tanstack/react-router";
import CreateAd from "@/pages/CreateAd";

export const Route = createFileRoute("/dashboard/create-ad")({
  component: CreateAd,
});
