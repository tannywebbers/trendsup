import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import AdminDBDiagnostics from "@/pages/admin/AdminDBDiagnostics";

export const Route = createFileRoute("/baki/stage/admin/db")({
  head: () => pageHead('Database diagnostics — TikSwap', "TikSwap admin area."),
  component: AdminDBDiagnostics,
});
