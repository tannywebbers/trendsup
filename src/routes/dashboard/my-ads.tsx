import { createFileRoute } from "@tanstack/react-router";
import MyAds from "@/pages/MyAds";

export const Route = createFileRoute("/dashboard/my-ads")({
  component: MyAds,
});
