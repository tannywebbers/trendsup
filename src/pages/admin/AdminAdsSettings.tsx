import { Megaphone, Check, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const PROVIDERS = [
  {
    label: "Adsterra",
    description: "Native, banner, social bar, popunders and more",
    href: "/baki/stage/admin/settings/ads/adsterra",
    icon: Megaphone,
    badge: "Supported",
    badgeVariant: "success" as const,
  },
  {
    label: "Google Ads (AdSense)",
    description: "Responsive banner and in-feed ads from Google AdSense",
    href: "/baki/stage/admin/settings/ads/google_ads",
    icon: Megaphone,
    badge: "Available",
    badgeVariant: "secondary" as const,
  },
];

export default function AdminAdsSettings() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin/settings")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Settings
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">Ads & Monetization</h1>
        <p className="text-sm text-muted-foreground mt-1">Choose an ad provider to configure placements</p>
      </div>
      <div className="p-4 rounded-lg bg-muted/50 border border-border flex items-start gap-2">
        <Check className="w-4 h-4 text-green-600 mt-0.5 shrink-0" />
        <p className="text-sm text-muted-foreground">
          Each provider has its own placements screen. You can run one provider at a time — enabling a placement under a
          provider switches that placement's code source.
        </p>
      </div>
      <SettingsList items={PROVIDERS} className="sm:grid-cols-2" />
    </div>
  );
}