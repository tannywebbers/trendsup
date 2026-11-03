import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import PaymentCallback from "@/pages/PaymentCallback";

export const Route = createFileRoute("/payment-callback")({
  head: () => pageHead('Payment status — TikSwap', 'Checking your payment status.'),
  component: PaymentCallback,
});
