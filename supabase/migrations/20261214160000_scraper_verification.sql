-- Scraper-backed task verification (Dec 14 batch)
-- Apply via the connected Supabase database migration tool / Management API,
-- then update database/schema.sql from the live catalog definitions.

-- Baseline stats captured when a user starts a Browse Contents task.
create table if not exists public.task_verification_snapshots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  ad_id uuid not null references public.ads (id) on delete cascade,
  baseline_stats jsonb not null,
  created_at timestamptz not null default now(),
  unique (user_id, ad_id)
);

-- Last known live stats per ad, for Browse Contents task cards.
create table if not exists public.ad_stats_cache (
  ad_id uuid primary key references public.ads (id) on delete cascade,
  stats jsonb not null,
  fetched_at timestamptz not null default now()
);

-- One row per raid post processed by end-of-raid contest verification.
create table if not exists public.raid_verifications (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.raid_sessions (id) on delete cascade,
  raid_post_id uuid not null references public.raid_posts (id) on delete cascade,
  comments_scanned integer not null default 0,
  matched_users integer not null default 0,
  credited_users integer not null default 0,
  reward_points integer not null default 0,
  created_at timestamptz not null default now(),
  unique (raid_post_id)
);

create index if not exists task_verification_snapshots_user_idx
  on public.task_verification_snapshots (user_id);
create index if not exists raid_verifications_session_idx
  on public.raid_verifications (session_id);

alter table public.task_verification_snapshots enable row level security;
alter table public.ad_stats_cache enable row level security;
alter table public.raid_verifications enable row level security;

drop policy if exists "Users can manage own verification snapshots" on public.task_verification_snapshots;
create policy "Users can manage own verification snapshots"
  on public.task_verification_snapshots for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Anyone can read ad stats cache" on public.ad_stats_cache;
create policy "Anyone can read ad stats cache"
  on public.ad_stats_cache for select
  to anon, authenticated
  using (true);

drop policy if exists "Admins and moderators can read raid verifications" on public.raid_verifications;
create policy "Admins and moderators can read raid verifications"
  on public.raid_verifications for select
  to authenticated
  using (
    public.has_role(auth.uid(), 'admin'::public.app_role)
    or public.has_role(auth.uid(), 'moderator'::public.app_role)
  );

grant all on table public.task_verification_snapshots to anon;
grant all on table public.task_verification_snapshots to authenticated;
grant all on table public.task_verification_snapshots to service_role;

grant all on table public.ad_stats_cache to anon;
grant all on table public.ad_stats_cache to authenticated;
grant all on table public.ad_stats_cache to service_role;

grant all on table public.raid_verifications to anon;
grant all on table public.raid_verifications to authenticated;
grant all on table public.raid_verifications to service_role;
