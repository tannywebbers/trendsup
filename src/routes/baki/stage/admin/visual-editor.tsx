import { createFileRoute } from "@tanstack/react-router";
import AdminVisualEditor from "@/pages/admin/AdminVisualEditor";

export const Route = createFileRoute("/baki/stage/admin/visual-editor")({ 
  component: AdminVisualEditor,
});
