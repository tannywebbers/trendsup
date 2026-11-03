import { createFileRoute } from "@tanstack/react-router";
import AdminSubmissions from "@/pages/admin/AdminSubmissions";

export const Route = createFileRoute("/baki/stage/admin/submissions")({ 
  component: AdminSubmissions,
});
