import { createFileRoute } from "@tanstack/react-router";
import TaskBrowser from "@/pages/TaskBrowser";

export const Route = createFileRoute("/dashboard/tasks")({
  component: TaskBrowser,
});
