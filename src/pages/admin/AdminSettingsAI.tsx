import { Bot, FileText, Sparkles, ArrowLeft } from "lucide-react";
import { Button } from "@/components/ui/button";
import { SettingsList } from "./components/SettingsList";
import { useNavigate } from "@/lib/rr-compat";

const AI_ITEMS = [
  {
    label: "AI Configuration",
    description: "API keys, model and pricing for the built-in AI assistant",
    href: "/baki/stage/admin/settings/ai/config",
    icon: Bot,
    badge: "",
  },
  {
    label: "AI Prompts",
    description: "Prompt templates for the chatbot and content features",
    href: "/baki/stage/admin/settings/ai/prompts",
    icon: FileText,
    badge: "",
  },
];

export default function AdminSettingsAI() {
  const navigate = useNavigate();
  return (
    <div className="space-y-6">
      <Button variant="outline" size="sm" onClick={() => navigate("/baki/stage/admin/settings")} className="mb-2">
        <ArrowLeft className="w-4 h-4 mr-2" /> Back to Settings
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">AI & Automation</h1>
        <p className="text-sm text-muted-foreground mt-1">Configure the AI assistant and prompt templates</p>
      </div>
      <div className="p-4 rounded-lg bg-muted/50 border border-border flex items-start gap-2">
        <Sparkles className="w-4 h-4 text-primary mt-0.5 shrink-0" />
        <p className="text-sm text-muted-foreground">
          Power the AI-powered features shown to users. Prompts control tone, length and behaviour.
        </p>
      </div>
      <SettingsList items={AI_ITEMS} />
    </div>
  );
}