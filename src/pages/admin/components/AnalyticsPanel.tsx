import { useState, useEffect, useMemo, useCallback } from "react";
import { BarChart3, LayoutGrid, Loader2, RefreshCw, Eye, LogIn, UserPlus, MousePointerClick, Megaphone, Gauge, Users, ArrowUpRight, ArrowDownRight } from "lucide-react";
import {
  ResponsiveContainer,
  AreaChart,
  Area,
  BarChart,
  Bar,
  XAxis,
  YAxis,
  Tooltip,
  CartesianGrid,
  Legend,
} from "recharts";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Input } from "@/components/ui/input";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { useToast } from "@/hooks/use-toast";
import {
  Period,
  getRange,
  fetchPricingRate,
  fetchPlatformStats,
  fetchAnalyticsSeries,
  fetchEngagementStats,
  pctChange,
  EngagementStats,
  PlatformStats,
  SeriesBucket,
  nairaToUsd,
} from "../lib/reports";
import { StatCards } from "./StatCards";

const NGX = "var(--muted-foreground)";
const GRID = "var(--border)";
const TOOLTIP_STYLE = {
  background: "var(--card)",
  border: "1px solid var(--border)",
  borderRadius: 8,
  color: "var(--foreground)",
  fontSize: 12,
} as const;

function DeltaChip({ current, prev }: { current: number; prev: number }) {
  if (current === 0 && prev === 0) return <span className="text-xs text-muted-foreground">no change</span>;
  const pct = pctChange(current, prev);
  const up = pct >= 0;
  return (
    <span className={`inline-flex items-center text-xs font-semibold ${up ? "text-green-600 dark:text-green-400" : "text-red-600 dark:text-red-400"}`}>
      {up ? <ArrowUpRight className="w-3.5 h-3.5" /> : <ArrowDownRight className="w-3.5 h-3.5" />}
      {Math.abs(pct).toFixed(1)}%
    </span>
  );
}

function EngagementSection({ engagement, series }: { engagement: EngagementStats; series: SeriesBucket[] }) {
  const cards: { icon: any; label: string; value: string; color: string; sub: React.ReactNode }[] = [
    {
      icon: Eye,
      label: "Page Views",
      value: engagement.pageViews.toLocaleString(),
      color: "text-blue-500",
      sub: <DeltaChip current={engagement.pageViews} prev={engagement.pageViewsPrev} />,
    },
    {
      icon: Users,
      label: "Sessions",
      value: engagement.sessions.toLocaleString(),
      color: "text-indigo-500",
      sub: <span className="text-xs text-muted-foreground">unique visits</span>,
    },
    {
      icon: Gauge,
      label: "Bounce Rate",
      value: `${engagement.bounceRate.toFixed(1)}%`,
      color: "text-amber-500",
      sub: <span className="text-xs text-muted-foreground">single-page sessions</span>,
    },
    {
      icon: LogIn,
      label: "Logins",
      value: engagement.logins.toLocaleString(),
      color: "text-green-500",
      sub: <DeltaChip current={engagement.logins} prev={engagement.loginsPrev} />,
    },
    {
      icon: UserPlus,
      label: "Signups",
      value: engagement.signups.toLocaleString(),
      color: "text-pink-500",
      sub: <span className="text-xs text-muted-foreground">{engagement.signupRate.toFixed(1)} per 100 sessions</span>,
    },
    {
      icon: MousePointerClick,
      label: "Clicks",
      value: engagement.clicks.toLocaleString(),
      color: "text-cyan-500",
      sub: <DeltaChip current={engagement.clicks} prev={engagement.clicksPrev} />,
    },
    {
      icon: Megaphone,
      label: "Ad Impressions",
      value: engagement.adImpressions.toLocaleString(),
      color: "text-violet-500",
      sub: <DeltaChip current={engagement.adImpressions} prev={engagement.adImpressionsPrev} />,
    },
    {
      icon: MousePointerClick,
      label: "Ad Clicks / CTR",
      value: `${engagement.adCtr.toFixed(2)}%`,
      color: "text-orange-500",
      sub: <span className="text-xs text-muted-foreground">{engagement.adClicks.toLocaleString()} clicks</span>,
    },
  ];

  return (
    <div className="space-y-4">
      <div>
        <h2 className="text-base font-medium">Audience &amp; Ads</h2>
        <p className="text-sm text-muted-foreground">Traffic, signups, logins, clicks and ad performance for the selected period</p>
      </div>

      {!engagement.tracked ? (
        <div className="bg-card border border-amber-300/60 rounded-xl p-5 text-sm">
          <p className="font-medium">Event tracking is not active yet</p>
          <p className="text-muted-foreground mt-1">
            Apply <code className="text-xs bg-muted px-1 py-0.5 rounded">supabase/migrations/20261214090000_analytics_events_banner_images.sql</code> in
            Supabase, then page views, logins, clicks and ad impressions will be collected here automatically.
          </p>
        </div>
      ) : (
        <>
          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-4">
            {cards.map((card) => (
              <div key={card.label} className="bg-card border border-border rounded-xl p-5">
                <div className="flex items-center gap-3">
                  <div className={`w-10 h-10 rounded-lg bg-muted flex items-center justify-center shrink-0 ${card.color}`}>
                    <card.icon className="w-5 h-5" />
                  </div>
                  <div className="min-w-0">
                    <div className="text-2xl font-semibold truncate">{card.value}</div>
                    <div className="text-sm text-muted-foreground">{card.label}</div>
                  </div>
                </div>
                <div className="mt-3">{card.sub}</div>
              </div>
            ))}
          </div>

          <div className="grid lg:grid-cols-2 gap-4">
            <div className="bg-card border border-border rounded-xl p-5">
              <h3 className="font-medium mb-1">Ad impressions by type</h3>
              <p className="text-sm text-muted-foreground mb-4">How many times each ad slot was shown, and how often it was clicked</p>
              {engagement.adsByType.length === 0 ? (
                <p className="text-sm text-muted-foreground py-6 text-center">No ad impressions in this period.</p>
              ) : (
                <div className="space-y-2">
                  <div className="flex text-xs font-semibold text-muted-foreground px-2">
                    <span className="flex-1">Ad type</span>
                    <span className="w-24 text-right">Impressions</span>
                    <span className="w-20 text-right">Clicks</span>
                    <span className="w-16 text-right">CTR</span>
                  </div>
                  {engagement.adsByType.map((a) => (
                    <div key={a.adType} className="flex items-center text-sm p-2 rounded-lg bg-muted/30 border border-border">
                      <span className="flex-1 font-medium truncate">{a.adType}</span>
                      <span className="w-24 text-right tabular-nums">{a.impressions.toLocaleString()}</span>
                      <span className="w-20 text-right tabular-nums">{a.clicks.toLocaleString()}</span>
                      <span className="w-16 text-right tabular-nums font-semibold text-primary">{a.ctr.toFixed(2)}%</span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div className="bg-card border border-border rounded-xl p-5">
              <h3 className="font-medium mb-1">Top pages</h3>
              <p className="text-sm text-muted-foreground mb-4">Most viewed pages in this period</p>
              {engagement.topPages.length === 0 ? (
                <p className="text-sm text-muted-foreground py-6 text-center">No page views in this period.</p>
              ) : (
                <div className="space-y-2">
                  {engagement.topPages.map((p) => (
                    <div key={p.path} className="flex items-center text-sm p-2 rounded-lg bg-muted/30 border border-border gap-2">
                      <span className="flex-1 font-medium truncate">{p.path}</span>
                      <Badge variant="secondary" className="tabular-nums">{p.views.toLocaleString()}</Badge>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>

          <div className="bg-card border border-border rounded-xl p-5">
            <div className="mb-4">
              <h2 className="text-base font-medium">Engagement</h2>
              <p className="text-sm text-muted-foreground">Page views, logins, clicks and ad impressions over time</p>
            </div>
            <div className="h-64">
              {series.length === 0 ? (
                <p className="text-sm text-muted-foreground text-center py-16">No data in this period.</p>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={series} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                    <CartesianGrid stroke={GRID} strokeDasharray="4 4" />
                    <XAxis dataKey="label" tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} />
                    <YAxis tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} width={60} />
                    <Tooltip contentStyle={TOOLTIP_STYLE} />
                    <Legend />
                    <Bar dataKey="pageViews" name="Page views" fill="#3b82f6" radius={[4, 4, 0, 0]} maxBarSize={42} />
                    <Bar dataKey="logins" name="Logins" fill="#22c55e" radius={[4, 4, 0, 0]} maxBarSize={42} />
                    <Bar dataKey="clicks" name="Clicks" fill="#f59e0b" radius={[4, 4, 0, 0]} maxBarSize={42} />
                    <Bar dataKey="adImpressions" name="Ad impressions" fill="#a855f7" radius={[4, 4, 0, 0]} maxBarSize={42} />
                  </BarChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>
        </>
      )}
    </div>
  );
}

export default function AnalyticsPanel() {
  const { toast } = useToast();
  const [period, setPeriod] = useState<Period>("monthly");
  const [customFrom, setCustomFrom] = useState("");
  const [customTo, setCustomTo] = useState("");
  const [view, setView] = useState<"cards" | "charts">("cards");
  const [currency, setCurrency] = useState<"NGN" | "USD">("NGN");
  const [stats, setStats] = useState<PlatformStats | null>(null);
  const [series, setSeries] = useState<SeriesBucket[]>([]);
  const [engagement, setEngagement] = useState<EngagementStats | null>(null);
  const [loading, setLoading] = useState(true);

  const range = useMemo(() => getRange(period, customFrom, customTo), [period, customFrom, customTo]);

  const fetchData = useCallback(async () => {
    setLoading(true);
    try {
      const rate = await fetchPricingRate();
      const [statsData, seriesData, engagementData] = await Promise.all([
        fetchPlatformStats(range.from, range.to, range.prevFrom, range.prevTo, rate),
        fetchAnalyticsSeries(range.from, range.to, rate),
        fetchEngagementStats(range.from, range.to, range.prevFrom, range.prevTo),
      ]);
      setStats(statsData);
      setSeries(seriesData);
      setEngagement(engagementData);
    } catch (error) {
      console.error("Error fetching analytics:", error);
      toast({ variant: "destructive", title: "Error", description: "Failed to load analytics." });
    } finally {
      setLoading(false);
    }
  }, [range, toast]);

  useEffect(() => {
    fetchData();
  }, [fetchData]);

  const fmtMoney = (naira: number) =>
    currency === "USD"
      ? `$${nairaToUsd(naira).toLocaleString(undefined, { maximumFractionDigits: 2 })}`
      : `₦${Math.round(naira).toLocaleString()}`;

  const revenueSeries = series.map((b) => ({ ...b, revenue: currency === "USD" ? nairaToUsd(b.revenueNaira) : b.revenueNaira }));

  return (
    <div className="space-y-6">
      {/* Filters */}
      <div className="flex flex-wrap items-center gap-3">
        <Select value={period} onValueChange={(v) => setPeriod(v as Period)}>
          <SelectTrigger className="w-44">
            <SelectValue placeholder="Period" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="daily">Daily</SelectItem>
            <SelectItem value="weekly">Weekly</SelectItem>
            <SelectItem value="monthly">Monthly</SelectItem>
            <SelectItem value="yearly">Yearly</SelectItem>
            <SelectItem value="custom">Custom range</SelectItem>
          </SelectContent>
        </Select>

        {period === "custom" && (
          <div className="flex items-center gap-2 flex-wrap">
            <Input type="date" value={customFrom} onChange={(e) => setCustomFrom(e.target.value)} className="w-auto" />
            <span className="text-sm text-muted-foreground">to</span>
            <Input type="date" value={customTo} onChange={(e) => setCustomTo(e.target.value)} className="w-auto" />
          </div>
        )}

        <Badge variant="secondary">
          {range.label} · {new Date(range.from).toLocaleDateString()} – {new Date(range.to).toLocaleDateString()}
        </Badge>

        <Button variant="outline" size="sm" onClick={fetchData} disabled={loading}>
          <RefreshCw className={`w-4 h-4 mr-2 ${loading ? "animate-spin" : ""}`} />
          Refresh
        </Button>

        <div className="ml-auto flex items-center gap-1 p-1 rounded-lg bg-muted">
          <button
            type="button"
            onClick={() => setView("charts")}
            className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-sm font-medium transition-colors ${
              view === "charts" ? "bg-card shadow-sm text-foreground" : "text-muted-foreground"
            }`}
          >
            <BarChart3 className="w-4 h-4" /> Charts
          </button>
          <button
            type="button"
            onClick={() => setView("cards")}
            className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-sm font-medium transition-colors ${
              view === "cards" ? "bg-card shadow-sm text-foreground" : "text-muted-foreground"
            }`}
          >
            <LayoutGrid className="w-4 h-4" /> Tile Card
          </button>
        </div>
      </div>

      {loading && !stats ? (
        <div className="flex justify-center py-20">
          <Loader2 className="w-8 h-8 animate-spin text-primary" />
        </div>
      ) : view === "cards" ? (
        <StatCards
          stats={stats}
          currency={currency}
          onToggleCurrency={() => setCurrency((c) => (c === "NGN" ? "USD" : "NGN"))}
          periodLabel={range.label}
        />
      ) : (
        <div className="space-y-4">
          <div className="bg-card border border-border rounded-xl p-5">
            <div className="mb-4">
              <h2 className="text-base font-medium">Points Overview</h2>
              <p className="text-sm text-muted-foreground">Streak points purchased vs rewarded (bonuses)</p>
            </div>
            <div className="h-72">
              {series.length === 0 ? (
                <p className="text-sm text-muted-foreground text-center py-16">No data in this period.</p>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <AreaChart data={series} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                    <defs>
                      <linearGradient id="purchased" x1="0" y1="0" x2="0" y2="1">
                        <stop offset="5%" stopColor="#22c55e" stopOpacity={0.45} />
                        <stop offset="95%" stopColor="#22c55e" stopOpacity={0.05} />
                      </linearGradient>
                      <linearGradient id="rewarded" x1="0" y1="0" x2="0" y2="1">
                        <stop offset="5%" stopColor="#06b6d4" stopOpacity={0.45} />
                        <stop offset="95%" stopColor="#06b6d4" stopOpacity={0.05} />
                      </linearGradient>
                    </defs>
                    <CartesianGrid stroke={GRID} strokeDasharray="4 4" />
                    <XAxis dataKey="label" tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} />
                    <YAxis tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} width={60} />
                    <Tooltip contentStyle={TOOLTIP_STYLE} />
                    <Legend />
                    <Area type="monotone" dataKey="purchased" name="Purchased (SP)" stroke="#22c55e" fill="url(#purchased)" strokeWidth={2} />
                    <Area type="monotone" dataKey="rewarded" name="Rewarded (SP)" stroke="#06b6d4" fill="url(#rewarded)" strokeWidth={2} />
                  </AreaChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          <div className="bg-card border border-border rounded-xl p-5">
            <div className="mb-4 flex items-center justify-between">
              <div>
                <h2 className="text-base font-medium">Ad Revenue</h2>
                <p className="text-sm text-muted-foreground">
                  From boosts & promotions {currency === "USD" ? "in USD" : "in Naira"}
                </p>
              </div>
              <Button variant="outline" size="sm" className="h-7 px-2 text-xs" onClick={() => setCurrency((c) => (c === "NGN" ? "USD" : "NGN"))}>
                {currency}
              </Button>
            </div>
            <div className="h-64">
              {revenueSeries.length === 0 ? (
                <p className="text-sm text-muted-foreground text-center py-16">No revenue in this period.</p>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={revenueSeries} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                    <CartesianGrid stroke={GRID} strokeDasharray="4 4" />
                    <XAxis dataKey="label" tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} />
                    <YAxis tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} width={60} />
                    <Tooltip contentStyle={TOOLTIP_STYLE} formatter={(v: number, n: string) => [fmtMoney(v), n]} />
                    <Legend />
                    <Bar dataKey="revenue" name="Revenue" fill="var(--primary)" radius={[4, 4, 0, 0]} maxBarSize={42} />
                  </BarChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          <div className="bg-card border border-border rounded-xl p-5">
            <div className="mb-4">
              <h2 className="text-base font-medium">Growth</h2>
              <p className="text-sm text-muted-foreground">New users vs content submissions</p>
            </div>
            <div className="h-64">
              {series.length === 0 ? (
                <p className="text-sm text-muted-foreground text-center py-16">No data in this period.</p>
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={series} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                    <CartesianGrid stroke={GRID} strokeDasharray="4 4" />
                    <XAxis dataKey="label" tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} />
                    <YAxis tick={{ fill: NGX, fontSize: 11 }} tickLine={false} axisLine={false} width={60} />
                    <Tooltip contentStyle={TOOLTIP_STYLE} />
                    <Legend />
                    <Bar dataKey="newUsers" name="New users" fill="#3b82f6" radius={[4, 4, 0, 0]} maxBarSize={42} />
                    <Bar dataKey="submissions" name="Submissions" fill="#a855f7" radius={[4, 4, 0, 0]} maxBarSize={42} />
                  </BarChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>
        </div>
      )}

      {engagement && <EngagementSection engagement={engagement} series={series} />}
    </div>
  );
}