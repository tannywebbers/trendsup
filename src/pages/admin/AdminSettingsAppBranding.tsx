import { Palette, Globe, Smartphone, Share2, Timer, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const ITEMS = [
  { label: "Branding", description: "App name, logo, favicon, colors and PWA icon", href: "/baki/stage/admin/settings/app-branding/branding", icon: Palette },
  { label: "SEO & Meta", description: "Meta title, description and search preview", href: "/baki/stage/admin/settings/app-branding/seo", icon: Globe },
  { label: "Platform", description: "Target social platform, points names and labels", href: "/baki/stage/admin/settings/app-branding/platform", icon: Smartphone },
  { label: "Social & Support", description: "Social links, community channel and support email", href: "/baki/stage/admin/settings/app-branding/social", icon: Share2 },
  { label: "Maintenance Mode", description: "Offline mode with countdown and custom HTML message", href: "/baki/stage/admin/settings/app-branding/maintenance", icon: Timer, badge: "New" },
];

export default function AdminSettingsAppBranding() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin/settings")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Settings
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">App Settings & Branding</h1>
        <p className="text-sm text-muted-foreground mt-1">Pick a section to edit</p>
      </div>
      <SettingsList items={ITEMS} />
    </div>
  );
}