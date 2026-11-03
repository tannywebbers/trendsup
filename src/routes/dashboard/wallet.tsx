import { createFileRoute } from "@tanstack/react-router";
import Wallet from "@/pages/Wallet";

export const Route = createFileRoute("/dashboard/wallet")({
  component: Wallet,
});
