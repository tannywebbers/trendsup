import { useParams } from "@/lib/rr-compat";
import AdminAppSettings from "./AdminAppSettings";

export default function AdminSettingsBrandingSection() {
  const { section } = useParams<{ section: string }>();
  const initialTab = ["branding", "seo", "platform", "social"].includes(section || "")
    ? (section as string)
    : "branding";

  return (
    <div className="space-y-6">
      <AdminAppSettings initialTab={initialTab} />
    </div>
  );
}