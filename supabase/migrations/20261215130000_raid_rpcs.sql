-- Raid RPCs used by the member Raid page (src/pages/Raid.tsx).
-- These functions were referenced by the client but never existed in the
-- live database, so raid state loading, joining, and post submission all
-- failed. Apply live, then mirror into database/schema.sql.

create or replace function public.get_raid_state(_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_session public.raid_sessions%rowtype;
  v_participation public.raid_participations%rowtype;
  v_today_post public.raid_posts%rowtype;
  v_today date := (now() at time zone 'utc')::date;
begin
  if auth.uid() is not null and auth.uid() <> _user_id then
    return jsonb_build_object(
      'success', false, 'active', false, 'message', 'unauthorized',
      'starts_at', null, 'ends_at', null, 'raid_link', null,
      'joined', false, 'joined_at', null,
      'post_window_start', null, 'post_window_end', null,
      'yesterday_eligible', false, 'today_post', null
    );
  end if;

  select * into v_session
  from public.raid_sessions
  where is_active = true
  order by created_at desc
  limit 1;

  if not found or (v_session.raid_end is not null and v_session.raid_end <= now()) then
    return jsonb_build_object(
      'success', true, 'active', false,
      'starts_at', null, 'ends_at', null, 'raid_link', null,
      'joined', false, 'joined_at', null,
      'post_window_start', null, 'post_window_end', null,
      'yesterday_eligible', exists (
        select 1 from public.raid_posts
        where user_id = _user_id and post_date = v_today - 1
      ),
      'today_post', null
    );
  end if;

  select * into v_participation
  from public.raid_participations
  where session_id = v_session.id and user_id = _user_id;

  select * into v_today_post
  from public.raid_posts
  where user_id = _user_id and post_date = v_today
  order by created_at desc
  limit 1;

  return jsonb_build_object(
    'success', true,
    'active', true,
    'starts_at', v_session.raid_start,
    'ends_at', v_session.raid_end,
    'raid_link', v_session.raid_link,
    'joined', v_participation.id is not null,
    'joined_at', v_participation.joined_at,
    'post_window_start', v_session.post_window_start,
    'post_window_end', v_session.post_window_end,
    'yesterday_eligible', exists (
      select 1 from public.raid_posts
      where user_id = _user_id and post_date = v_today - 1
    ),
    'today_post', case when v_today_post.id is null then null else jsonb_build_object(
      'id', v_today_post.id,
      'post_url', v_today_post.post_url,
      'status', v_today_post.status
    ) end
  );
end;
$$;

create or replace function public.join_raid(_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.raid_sessions%rowtype;
begin
  if auth.uid() is not null and auth.uid() <> _user_id then
    return jsonb_build_object('success', false, 'message', 'unauthorized');
  end if;

  select * into v_session
  from public.raid_sessions
  where is_active = true
  order by created_at desc
  limit 1;

  if not found or (v_session.raid_end is not null and v_session.raid_end <= now()) then
    return jsonb_build_object('success', false, 'message', 'No raid is live right now.');
  end if;

  if v_session.raid_start is not null and now() < v_session.raid_start then
    return jsonb_build_object('success', false, 'message', 'The raid has not started yet.');
  end if;

  if exists (
    select 1 from public.raid_participations
    where session_id = v_session.id and user_id = _user_id
  ) then
    return jsonb_build_object('success', false, 'message', 'You are already in the raid.');
  end if;

  insert into public.raid_participations (session_id, user_id, status)
  values (v_session.id, _user_id, 'joined');

  return jsonb_build_object('success', true, 'message', 'Joined the raid!');
end;
$$;

create or replace function public.submit_raid_post(_user_id uuid, p_post_url text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.raid_sessions%rowtype;
  v_url text := btrim(coalesce(p_post_url, ''));
  v_today date := (now() at time zone 'utc')::date;
  v_post_id uuid;
begin
  if auth.uid() is not null and auth.uid() <> _user_id then
    return jsonb_build_object('success', false, 'message', 'unauthorized');
  end if;

  if v_url = '' then
    return jsonb_build_object('success', false, 'message', 'Please paste your TikTok post link');
  end if;

  if position('tiktok.com' in lower(v_url)) = 0 then
    return jsonb_build_object('success', false, 'message', 'Please submit a TikTok link');
  end if;

  select * into v_session
  from public.raid_sessions
  where is_active = true
  order by created_at desc
  limit 1;

  if not found or (v_session.raid_end is not null and v_session.raid_end <= now()) then
    return jsonb_build_object('success', false, 'message', 'No raid is live right now.');
  end if;

  if v_session.post_window_start is not null and now() < v_session.post_window_start then
    return jsonb_build_object('success', false, 'message', 'Post submissions have not opened yet.');
  end if;

  if v_session.post_window_end is not null and now() > v_session.post_window_end then
    return jsonb_build_object('success', false, 'message', 'Post submissions are closed.');
  end if;

  if exists (
    select 1 from public.raid_posts
    where user_id = _user_id and post_date = v_today
  ) then
    return jsonb_build_object('success', false, 'message', 'You already submitted a post today.');
  end if;

  insert into public.raid_posts (user_id, post_url, post_date, status)
  values (_user_id, v_url, v_today, 'pending')
  returning id into v_post_id;

  return jsonb_build_object(
    'success', true,
    'message', 'Post submitted for the raid!',
    'post_id', v_post_id
  );
end;
$$;

grant execute on function public.get_raid_state(uuid) to authenticated;
grant execute on function public.get_raid_state(uuid) to service_role;
grant execute on function public.join_raid(uuid) to authenticated;
grant execute on function public.join_raid(uuid) to service_role;
grant execute on function public.submit_raid_post(uuid, text) to authenticated;
grant execute on function public.submit_raid_post(uuid, text) to service_role;
