-- Analytics events + image slide banners (Dec 14 batch)
-- Apply via the connected Supabase database migration tool / SQL editor,
-- then regenerate database/schema.sql from the live database.

-- ---------------------------------------------------------------------------
-- 1) analytics_events: page views, logins, signups, clicks, ad impressions
-- ---------------------------------------------------------------------------
create table if not exists public.analytics_events (
  id uuid primary key default gen_random_uuid(),
  event_type text not null check (
    event_type in ('page_view', 'login', 'signup', 'click', 'ad_impression', 'ad_click')
  ),
  user_id uuid references auth.users (id) on delete set null,
  path text,
  ad_type text,
  provider text,
  session_id text,
  referrer text,
  user_agent text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists analytics_events_type_created_idx
  on public.analytics_events (event_type, created_at desc);
create index if not exists analytics_events_created_idx
  on public.analytics_events (created_at desc);
create index if not exists analytics_events_session_idx
  on public.analytics_events (session_id);
create index if not exists analytics_events_ad_type_idx
  on public.analytics_events (ad_type, created_at desc);

alter table public.analytics_events enable row level security;

-- Anyone (anon or signed-in) may record an event; only admins/moderators read.
drop policy if exists "Anyone can insert analytics events" on public.analytics_events;
create policy "Anyone can insert analytics events"
  on public.analytics_events for insert
  to anon, authenticated
  with check (true);

drop policy if exists "Admins and moderators can read analytics events" on public.analytics_events;
create policy "Admins and moderators can read analytics events"
  on public.analytics_events for select
  to authenticated
  using (
    public.has_role(auth.uid(), 'admin'::public.app_role)
    or public.has_role(auth.uid(), 'moderator'::public.app_role)
  );

-- ---------------------------------------------------------------------------
-- 2) sliding_banners: image-only rectangular slides with a click-through link
--    `message` stays for legacy text banners (e.g. announcement marquee);
--    new raid-manager banners set image_url + link_url and leave message null.
-- ---------------------------------------------------------------------------
alter table public.sliding_banners
  add column if not exists image_url text,
  add column if not exists link_url text;

alter table public.sliding_banners
  alter column message drop not null;

alter table public.sliding_banners
  drop constraint if exists sliding_banners_message_check,
  drop constraint if exists sliding_banners_message_nonempty;

alter table public.sliding_banners
  drop constraint if exists sliding_banners_content_check;

alter table public.sliding_banners
  add constraint sliding_banners_content_check check (
    (image_url is not null and length(image_url) > 0)
    or (message is not null and length(both from trim(message)) > 0)
  );
