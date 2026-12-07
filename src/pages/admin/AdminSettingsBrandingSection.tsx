import { useParams } from "@/lib/rr-compat";
import { ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import AdminAppSettings from "./AdminAppSettings";
import { useNavigate } from "@/lib/rr-compat";

export default function AdminSettingsBrandingSection() {
  const { section } = useParams<{ section: string }>();
  const navigate = useNavigate();
  const initialTab = ["branding", "seo", "platform", "social"].includes(section || "")
    ? (section as string)
    : "branding";

  return (
    <div className="space-y-6">
      <div className="flex items-center gap-3">
        <Button variant="ghost" size="icon" onClick={() => navigate("/baki/stage/admin/settings/app-branding")}>
          <ArrowLeft className="w-5 h-5" />
        </Button>
        <div>
          <h1 className="text-2xl font-semibold">App Settings & Branding</h1>
          <p className="text-sm text-muted-foreground mt-1">Editing {initialTab}</p>
        </div>
      </div>
      <AdminAppSettings initialTab={initialTab} />
    </div>
  );
}