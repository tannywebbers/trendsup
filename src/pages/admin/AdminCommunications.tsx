import { Radio, Megaphone, Mail, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const ITEMS = [
  { label: "Broadcast", description: "Send a single message to every user on the platform", href: "/baki/stage/admin/communications/broadcast", icon: Radio },
  { label: "Announcements", description: "Create and manage platform announcements", href: "/baki/stage/admin/communications/announcements", icon: Megaphone, badge: "New" },
  { label: "Email Campaigns", description: "Compose and send emails to users", href: "/baki/stage/admin/communications/email-campaigns", icon: Mail },
];

export default function AdminCommunications() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Admin
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">Communications</h1>
        <p className="text-sm text-muted-foreground mt-1">Broadcast messages, announcements and email campaigns</p>
      </div>
      <SettingsList items={ITEMS} />
    </div>
  );
}