import { Banknote, BadgeDollarSign, Gift, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const ITEMS = [
  { label: "Paystack Payments", description: "Public/secret keys, test mode and payment config", href: "/baki/stage/admin/settings/paystack", icon: Banknote },
  { label: "Pricing & Boosts", description: "Points exchange rate and content boost costs", href: "/baki/stage/admin/settings/pricing", icon: BadgeDollarSign },
  { label: "Points & Bonuses", description: "Welcome bonus and referral commissions", href: "/baki/stage/admin/settings/bonus", icon: Gift },
];

export default function AdminSettingsPaystackPricing() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin/settings")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Settings
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">Paystack & Pricing Settings</h1>
        <p className="text-sm text-muted-foreground mt-1">Payments, pricing and bonus economy</p>
      </div>
      <SettingsList items={ITEMS} />
    </div>
  );
}