import { createFileRoute } from "@tanstack/react-router";
import { pageHead } from "@/lib/page-head";
import ContactUs from "@/pages/ContactUs";

export const Route = createFileRoute("/contact")({
  head: () => pageHead('Contact Us — TikSwap', 'Get in touch with the TikSwap team.'),
  component: ContactUs,
});
