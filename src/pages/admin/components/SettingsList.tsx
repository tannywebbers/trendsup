import { ArrowLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { useNavigate } from "@/lib/rr-compat";

export interface SettingsListItem {
  label: string;
  description?: string;
  href: string;
  icon?: any;
  badge?: string;
  badgeVariant?: "default" | "secondary" | "destructive" | "outline" | "success" | "warning";
}

export function SettingsHeader({
  title,
  description,
  backHref,
}: {
  title: string;
  description?: string;
  backHref: string;
}) {
  const navigate = useNavigate();
  return (
    <div className="flex items-center gap-3">
      <Button
        variant="ghost"
        size="icon"
        onClick={() => navigate(backHref)}
        aria-label="Back"
      >
        <ArrowLeft className="w-5 h-5" />
      </Button>
      <div>
        <h1 className="text-2xl font-semibold">{title}</h1>
        {description && <p className="text-sm text-muted-foreground mt-1">{description}</p>}
      </div>
    </div>
  );
}

function ItemCard({ item }: { item: SettingsListItem }) {
  const navigate = useNavigate();
  const Icon = item.icon;
  const handleClick = () => {
    navigate(item.href);
  };
  return (
    <div
      onClick={handleClick}
      className="flex items-center gap-4 p-4 rounded-xl bg-card border border-border hover:border-primary/40 transition-colors cursor-pointer"
      role="button"
    >
      {Icon ? (
        <div className="w-11 h-11 rounded-lg bg-muted flex items-center justify-center shrink-0 text-primary">
          <Icon className="w-5 h-5" />
        </div>
      ) : null}
      <div className="flex-1 min-w-0">
        <div className="flex items-center gap-2">
          <p className="font-medium truncate">{item.label}</p>
          {item.badge && (
            <Badge variant={item.badgeVariant || "secondary"} className="shrink-0">
              {item.badge}
            </Badge>
          )}
        </div>
        {item.description && <p className="text-sm text-muted-foreground line-clamp-1">{item.description}</p>}
      </div>
      <ChevronRight className="w-5 h-5 text-muted-foreground shrink-0" />
    </div>
  );
}

export function SettingsList({
  items,
  className = "",
}: {
  items: SettingsListItem[];
  className?: string;
}) {
  return (
    <>
      {/* Mobile: compact list */}
      <div className={`sm:hidden space-y-3 ${className}`}>
        {items.map((item) => (
          <ItemCard key={item.href} item={item} />
        ))}
      </div>
      {/* Desktop: cards grid */}
      <div className={`hidden sm:grid sm:grid-cols-2 xl:grid-cols-3 gap-4 ${className}`}>
        {items.map((item) => (
          <ItemCard key={item.href} item={item} />
        ))}
      </div>
    </>
  );
}