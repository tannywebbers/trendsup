import { createFileRoute } from "@tanstack/react-router";
import AdminPrompts from "@/pages/admin/AdminPrompts";

export const Route = createFileRoute("/baki/stage/admin/prompts")({ 
  component: AdminPrompts,
});
