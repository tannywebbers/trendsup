import { createFileRoute } from "@tanstack/react-router";
import Wall from "@/pages/Wall";

export const Route = createFileRoute("/dashboard/wall")({
  component: Wall,
});
