import { Server, Shield, FileText, Activity, Check, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const EMAIL_ITEMS = [
  {
    label: "SMTP Configuration & Test Email",
    description: "Connect any SMTP provider (Brevo, SendGrid, Mailgun…) and send a test",
    href: "/baki/stage/admin/settings/email/smtp",
    icon: Server,
    badge: "",
  },
  {
    label: "Allowed Email Domains",
    description: "Restrict signups to specific email domains",
    href: "/baki/stage/admin/settings/email/domains",
    icon: Shield,
    badge: "",
  },
  {
    label: "Email Templates",
    description: "Edit subjects and HTML bodies for every email",
    href: "/baki/stage/admin/settings/email/templates",
    icon: FileText,
    badge: "",
  },
  {
    label: "Delivery Logs",
    description: "Sent/failed status and open tracking for every email",
    href: "/baki/stage/admin/settings/email/logs",
    icon: Activity,
    badge: "",
  },
];

export default function AdminEmailMenu() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin/settings")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Settings
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">Email & SMTP</h1>
        <p className="text-sm text-muted-foreground mt-1">Configure email delivery, templates and tracking</p>
      </div>
      <div className="p-4 rounded-lg bg-muted/50 border border-border flex items-start gap-2">
        <Check className="w-4 h-4 text-green-600 mt-0.5 shrink-0" />
        <p className="text-sm text-muted-foreground">
          Every email is logged in the delivery logs and includes a tracking pixel that records when it's opened.
        </p>
      </div>
      <SettingsList items={EMAIL_ITEMS} />
    </div>
  );
}