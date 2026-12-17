--
-- PostgreSQL database dump
--

\restrict 70hjauQzeZO1HlAkYN79N8AatYJq32a91K2Bet53lLCCfHzj2MMxJd0XvGo8cCm

-- Dumped from database version 17.6
-- Dumped by pg_dump version 17.11

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: app_role; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.app_role AS ENUM (
    'admin',
    'moderator',
    'user',
    'owner',
    'administrator',
    'support',
    'finance'
);


--
-- Name: task_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.task_status AS ENUM (
    'pending',
    'approved',
    'rejected',
    'needs_review'
);


--
-- Name: task_type; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.task_type AS ENUM (
    'like',
    'comment',
    'save',
    'watch',
    'follow',
    'combo_mini',
    'combo_large'
);


--
-- Name: credit_purchase_points(uuid, integer, numeric, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  inserted_tx_id uuid;
  new_balance integer;
  referrer_profile_id uuid;
  user_profile_id uuid;
  commission_pct numeric;
  commission_pts integer;
BEGIN
  IF _user_id IS NULL OR _reference IS NULL OR length(trim(_reference)) = 0 THEN
    RAISE EXCEPTION 'Missing user_id or reference';
  END IF;

  IF _points IS NULL OR _points <= 0 THEN
    RAISE EXCEPTION 'Invalid points';
  END IF;

  INSERT INTO public.transactions (user_id, amount, type, description, reference_id)
  VALUES (
    _user_id,
    _points,
    'purchase',
    format('Purchased %s Streak Points for ₦%s', _points, _amount_paid),
    _reference
  )
  ON CONFLICT (reference_id) DO NOTHING
  RETURNING id INTO inserted_tx_id;

  IF inserted_tx_id IS NULL THEN
    RETURN jsonb_build_object('success', true, 'already_processed', true);
  END IF;

  UPDATE public.profiles
  SET tik_points = tik_points + _points
  WHERE user_id = _user_id
  RETURNING tik_points, id, referred_by INTO new_balance, user_profile_id, referrer_profile_id;

  IF new_balance IS NULL THEN
    RAISE EXCEPTION 'Profile not found for user_id %', _user_id;
  END IF;

  IF referrer_profile_id IS NOT NULL THEN
    SELECT COALESCE((value->>'referral_commission_percentage')::numeric, 0)
    INTO commission_pct
    FROM public.platform_settings
    WHERE key = 'bonus_settings';
    
    IF commission_pct > 0 THEN
      commission_pts := floor(_points * (commission_pct / 100));
      
      IF commission_pts > 0 THEN
        UPDATE public.profiles
        SET tik_points = tik_points + commission_pts
        WHERE id = referrer_profile_id;
        
        INSERT INTO public.referral_commissions (
          referrer_id, 
          referred_id, 
          transaction_id, 
          purchase_amount, 
          commission_percentage, 
          commission_points
        )
        VALUES (
          referrer_profile_id,
          user_profile_id,
          inserted_tx_id,
          _points,
          commission_pct,
          commission_pts
        );
        
        INSERT INTO public.transactions (user_id, amount, type, description, reference_id)
        SELECT p.user_id, commission_pts, 'referral_commission', 
               format('Referral commission (%s%%) from referred user purchase', commission_pct),
               _reference || '_commission'
        FROM public.profiles p
        WHERE p.id = referrer_profile_id;
        
        INSERT INTO public.notifications (user_id, type, title, message)
        SELECT p.user_id, 'points_earned', 'Referral Commission!',
               format('You earned %s Streak Points from a referred user purchase!', commission_pts)
        FROM public.profiles p
        WHERE p.id = referrer_profile_id;
      END IF;
    END IF;
  END IF;

  INSERT INTO public.notifications (user_id, type, title, message, reference_id)
  VALUES (
    _user_id,
    'points_earned',
    'Points Purchased!',
    format('You successfully purchased %s Streak Points.', _points),
    NULL
  );

  RETURN jsonb_build_object(
    'success', true,
    'already_processed', false,
    'transaction_id', inserted_tx_id,
    'new_balance', new_balance
  );
END;
$$;


--
-- Name: end_support_chat(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.end_support_chat(p_ticket_id uuid) RETURNS jsonb
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$ 
  UPDATE support_tickets SET status = 'closed', updated_at = now() WHERE ticket_id = p_ticket_id 
  RETURNING jsonb_build_object(
    'id', id,
    'ticket_id', ticket_id,
    'status', status,
    'updated_at', updated_at
  ) 
$$;


--
-- Name: end_support_chat(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.end_support_chat(p_ticket_id uuid, p_resolved boolean DEFAULT false) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF auth.uid() IS NULL OR p_ticket_id IS NULL THEN RETURN; END IF;
  UPDATE public.support_tickets
  SET status = CASE WHEN COALESCE(p_resolved, false) THEN 'resolved' ELSE 'closed' END,
      user_read_at = now(), staff_read_at = now()
  WHERE id = p_ticket_id
    AND (user_id = auth.uid() OR public.lc_staff());
END $$;


--
-- Name: ensure_support_ticket(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_support_ticket() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE t public.support_tickets;
BEGIN
  IF auth.uid() IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO t FROM public.support_tickets
  WHERE user_id = auth.uid() AND status NOT IN ('resolved','closed')
  ORDER BY updated_at DESC LIMIT 1;
  IF NOT FOUND THEN
    INSERT INTO public.support_tickets (user_id, subject, status)
    VALUES (auth.uid(), 'Live chat', 'pending') RETURNING * INTO t;
  END IF;
  RETURN jsonb_build_object('id', t.id, 'ticket_id', t.id, 'status', t.status);
END $$;


--
-- Name: get_public_branding(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_public_branding() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT jsonb_build_object(
    'name', COALESCE(app_name, 'TrendUp'),
    'tagline', '',
    'logo_url', COALESCE(logo_url, ''),
    'logo_path', '',
    'support_email', COALESCE(support_email, ''),
    'live_chat_welcome', COALESCE(live_chat_welcome, 'Hello {name}! 👋 Welcome to support. How can we help you today?')
  )
  FROM public.app_settings
  LIMIT 1;
$$;


--
-- Name: get_support_ticket(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_support_ticket(p_ticket_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE t public.support_tickets;
BEGIN
  IF auth.uid() IS NULL OR p_ticket_id IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO t FROM public.support_tickets WHERE id = p_ticket_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF t.user_id <> auth.uid() AND NOT public.lc_staff() THEN RETURN NULL; END IF;

  RETURN jsonb_build_object(
    'ticket', to_jsonb(t) || jsonb_build_object(
      'staff', CASE WHEN t.assigned_to IS NULL THEN NULL ELSE
        (SELECT jsonb_build_object('id', p.id, 'username', p.tiktok_username, 'full_name', NULLIF(btrim(COALESCE(p.first_name,'') || ' ' || COALESCE(p.last_name,'')), ''))
         FROM public.profiles p WHERE p.user_id = t.assigned_to) END,
      'customer', (
        SELECT jsonb_build_object(
          'id', p.id, 'username', p.tiktok_username, 'full_name', NULLIF(btrim(COALESCE(p.first_name,'') || ' ' || COALESCE(p.last_name,'')), ''),
          'email', (SELECT u.email FROM auth.users u WHERE u.id = t.user_id))
        FROM public.profiles p WHERE p.user_id = t.user_id)
    ),
    'messages', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', m.id, 'body', m.body, 'is_staff', m.is_staff, 'staff', m.is_staff,
        'created_at', m.created_at,
        'attachment_path', m.attachment_path, 'attachment_name', m.attachment_name,
        'attachment_type', m.attachment_type, 'attachment_size', m.attachment_size,
        'author_name', (SELECT COALESCE(NULLIF(btrim(COALESCE(p.first_name,'') || ' ' || COALESCE(p.last_name,'')), ''), p.tiktok_username) FROM public.profiles p WHERE p.user_id = m.user_id)
      ) ORDER BY m.created_at)
      FROM public.support_messages m WHERE m.ticket_id = t.id
    ), '[]'::jsonb)
  );
END $$;


--
-- Name: handle_new_user(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  initial_role public.app_role;
  animal_avatars text[];
  random_avatar text;
  new_referral_code text;
  referrer_profile_id uuid;
  welcome_bonus_amount integer;
  referral_param text;
  safe_tiktok_username text;
  new_profile_id uuid;
BEGIN
  -- Get animal avatars array
  animal_avatars := ARRAY['🦊', '🐼', '🦁', '🐯', '🐻', '🐨', '🐮', '🐷', '🐸', '🐵', '🐔', '🐧', '🐦', '🦆', '🦅', '🦉', '🐺', '🐗', '🐴', '🦄', '🐝', '🦋', '🐌', '🐢', '🐍', '🦎', '🦖', '🐙', '🦀', '🐠', '🐬', '🦈', '🐳'];
  
  -- Pick random avatar
  random_avatar := animal_avatars[1 + floor(random() * array_length(animal_avatars, 1))::int];
  
  -- Generate unique referral code
  new_referral_code := upper(substring(replace(NEW.id::text, '-', '') from 1 for 8));
  
  -- SAFETY: Ensure tiktok_username is never null
  safe_tiktok_username := COALESCE(
    NULLIF(TRIM(NEW.raw_user_meta_data ->> 'tiktok_username'), ''),
    'user_' || left(replace(NEW.id::text, '-', ''), 10)
  );
  
  -- Get welcome bonus from platform settings (default to 0 if not found)
  SELECT COALESCE((value->>'welcome_bonus')::integer, 0)
  INTO welcome_bonus_amount
  FROM public.platform_settings
  WHERE key = 'bonus_settings';
  
  IF welcome_bonus_amount IS NULL THEN
    welcome_bonus_amount := 0;
  END IF;
  
  -- Get referral code from user metadata
  referral_param := NEW.raw_user_meta_data->>'referral_code';
  
  -- Find referrer if referral code provided
  IF referral_param IS NOT NULL AND referral_param != '' THEN
    SELECT id INTO referrer_profile_id
    FROM public.profiles
    WHERE referral_code = upper(referral_param);
  END IF;
  
  -- Create profile with all required fields populated
  INSERT INTO public.profiles (
    user_id, 
    email, 
    first_name, 
    last_name, 
    tiktok_username, 
    avatar_url,
    country,
    referral_code,
    referred_by,
    tik_points
  )
  VALUES (
    NEW.id,
    COALESCE(NEW.email, 'no-email@placeholder.local'),
    NEW.raw_user_meta_data ->> 'first_name',
    NEW.raw_user_meta_data ->> 'last_name',
    safe_tiktok_username,
    random_avatar,
    NEW.raw_user_meta_data ->> 'country',
    new_referral_code,
    referrer_profile_id,
    COALESCE(welcome_bonus_amount, 0)
  )
  RETURNING id INTO new_profile_id;

  -- If there's a referrer, create a referral record
  IF referrer_profile_id IS NOT NULL AND new_profile_id IS NOT NULL THEN
    INSERT INTO public.referrals (referrer_id, referred_id)
    VALUES (referrer_profile_id, new_profile_id);
  END IF;

  -- Create welcome bonus transaction if bonus > 0
  IF welcome_bonus_amount > 0 THEN
    INSERT INTO public.transactions (user_id, amount, type, description)
    VALUES (
      NEW.id,
      welcome_bonus_amount,
      'bonus',
      'Welcome bonus'
    );
    
    INSERT INTO public.notifications (user_id, type, title, message)
    VALUES (
      NEW.id,
      'points_earned',
      'Welcome Bonus!',
      format('You received %s Streak Points as a welcome bonus!', welcome_bonus_amount)
    );
  END IF;

  -- Bootstrap admin by email
  IF lower(NEW.email) = 'admin@trendup.com' THEN
    initial_role := 'admin'::public.app_role;
  ELSE
    initial_role := 'user'::public.app_role;
  END IF;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, initial_role);

  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    RAISE WARNING 'handle_new_user error: % %', SQLERRM, SQLSTATE;
    INSERT INTO public.profiles (user_id, email, tiktok_username)
    VALUES (
      NEW.id,
      COALESCE(NEW.email, 'no-email@placeholder.local'),
      'user_' || left(replace(NEW.id::text, '-', ''), 10)
    )
    ON CONFLICT (user_id) DO NOTHING;
    
    INSERT INTO public.user_roles (user_id, role)
    VALUES (NEW.id, 'user'::public.app_role)
    ON CONFLICT (user_id, role) DO NOTHING;
    
    RETURN NEW;
END;
$$;


--
-- Name: get_raid_state(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_raid_state(_user_id uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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


--
-- Name: has_role(uuid, public.app_role); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.has_role(_user_id uuid, _role public.app_role) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = _user_id
      AND role = _role
  )
$$;


--
-- Name: join_raid(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.join_raid(_user_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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


--
-- Name: submit_raid_post(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.submit_raid_post(_user_id uuid, p_post_url text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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


--
-- Name: lc_staff(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.lc_staff(uid uuid DEFAULT auth.uid()) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT uid IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.user_roles ur
    WHERE ur.user_id = uid
      AND lower(ur.role::text) IN ('admin','moderator','staff','support')
  );
$$;


--
-- Name: lc_touch_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.lc_touch_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$ BEGIN new.updated_at = now(); RETURN new; END $$;


--
-- Name: list_support_tickets(text, text, integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.list_support_tickets(p_status text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF NOT public.lc_staff() THEN
    RAISE EXCEPTION 'Only support staff can list tickets.';
  END IF;
  RETURN (
    WITH base AS (
      SELECT t.*,
        (SELECT jsonb_build_object(
           'id', p.id, 'username', p.tiktok_username, 'full_name', NULLIF(btrim(COALESCE(p.first_name,'') || ' ' || COALESCE(p.last_name,'')), ''),
           'email', (SELECT u.email FROM auth.users u WHERE u.id = t.user_id))
         FROM public.profiles p WHERE p.user_id = t.user_id) AS customer,
        (SELECT jsonb_build_object('id', a.id, 'username', a.tiktok_username, 'full_name', NULLIF(btrim(COALESCE(a.first_name,'') || ' ' || COALESCE(a.last_name,'')), ''))
         FROM public.profiles a WHERE a.user_id = t.assigned_to) AS assigned,
        (SELECT count(*) FROM public.support_messages m WHERE m.ticket_id = t.id) AS message_count,
        (SELECT count(*) FROM public.support_messages m
         WHERE m.ticket_id = t.id AND m.is_staff = false
           AND m.created_at > COALESCE(t.staff_read_at, timestamptz '-infinity')) AS unread_replies
      FROM public.support_tickets t
      WHERE (p_status IS NULL OR p_status = '' OR t.status = p_status)
        AND (p_search IS NULL OR p_search = '' OR t.subject ILIKE '%' || p_search || '%')
    )
    SELECT jsonb_build_object(
      'count', (SELECT count(*) FROM base),
      'items', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', b.id, 'subject', b.subject, 'status', b.status,
            'updated_at', b.updated_at, 'created_at', b.created_at,
            'customer', b.customer, 'assigned', b.assigned,
            'message_count', b.message_count, 'unread_replies', b.unread_replies
          ) ORDER BY b.updated_at DESC)
        FROM (SELECT * FROM base ORDER BY updated_at DESC LIMIT p_limit OFFSET p_offset) b
      ), '[]'::jsonb)
    )
  );
END $$;


--
-- Name: mark_support_ticket_read(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.mark_support_ticket_read(p_ticket_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF p_ticket_id IS NULL OR auth.uid() IS NULL THEN RETURN; END IF;
  IF public.lc_staff() THEN
    UPDATE public.support_tickets SET staff_read_at = now() WHERE id = p_ticket_id;
  ELSE
    UPDATE public.support_tickets SET user_read_at = now()
    WHERE id = p_ticket_id AND user_id = auth.uid();
  END IF;
END $$;


--
-- Name: my_chat_summary(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.my_chat_summary() RETURNS jsonb
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT jsonb_build_object('unread', count(*))
  FROM public.support_messages m
  JOIN public.support_tickets t ON t.id = m.ticket_id
  WHERE t.user_id = auth.uid()
    AND t.status NOT IN ('resolved','closed')
    AND m.is_staff = true
    AND m.created_at > COALESCE(t.user_read_at, timestamptz '-infinity');
$$;


--
-- Name: open_support_chat(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.open_support_chat() RETURNS jsonb
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT jsonb_build_object('id', t.id, 'ticket_id', t.id, 'status', t.status)
  FROM public.support_tickets t
  WHERE t.user_id = auth.uid()
    AND t.status NOT IN ('resolved','closed')
  ORDER BY t.updated_at DESC
  LIMIT 1;
$$;


--
-- Name: open_support_ticket(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.open_support_ticket(p_ticket_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF NOT public.lc_staff() THEN
    RAISE EXCEPTION 'Only support staff can open tickets.';
  END IF;
  UPDATE public.support_tickets
  SET assigned_to = COALESCE(assigned_to, auth.uid()),
      status = 'open',
      staff_read_at = now()
  WHERE id = p_ticket_id;
END $$;


--
-- Name: record_email_open(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.record_email_open(delivery_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
    update public.email_deliveries
    set opened_at = coalesce(opened_at, now())
    where id = delivery_id
      and opened_at is null;
end;
$$;


--
-- Name: reply_support_ticket(uuid, text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_message text, p_is_staff boolean) RETURNS jsonb
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$ 
  INSERT INTO support_messages (ticket_id, message, is_staff, created_at) 
  VALUES (p_ticket_id, p_message, p_is_staff, now()) 
  RETURNING jsonb_build_object(
    'id', id,
    'ticket_id', ticket_id,
    'message', message,
    'is_staff', is_staff,
    'created_at', created_at
  ) 
$$;


--
-- Name: reply_support_ticket(uuid, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_body text DEFAULT ''::text, p_attachment jsonb DEFAULT NULL::jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE t public.support_tickets; staff boolean;
BEGIN
  IF auth.uid() IS NULL OR p_ticket_id IS NULL THEN
    RAISE EXCEPTION 'You must be signed in to send a message.';
  END IF;
  SELECT * INTO t FROM public.support_tickets WHERE id = p_ticket_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Chat not found.'; END IF;
  IF t.user_id <> auth.uid() AND NOT public.lc_staff() THEN
    RAISE EXCEPTION 'You cannot post in this chat.';
  END IF;

  staff := public.lc_staff() AND t.user_id <> auth.uid();

  INSERT INTO public.support_messages
    (ticket_id, user_id, body, is_staff,
     attachment_path, attachment_name, attachment_type, attachment_size)
  VALUES (
    p_ticket_id, auth.uid(), COALESCE(p_body, ''), staff,
    p_attachment->>'path', p_attachment->>'name', p_attachment->>'type',
    NULLIF(p_attachment->>'size','')::bigint);

  IF staff THEN
    UPDATE public.support_tickets
    SET staff_read_at = now(),
        assigned_to = COALESCE(assigned_to, auth.uid()),
        status = 'open'
    WHERE id = p_ticket_id;
  ELSE
    UPDATE public.support_tickets SET user_read_at = now()
    WHERE id = p_ticket_id AND user_id = auth.uid();
  END IF;
END $$;


--
-- Name: rls_auto_enable(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rls_auto_enable() RETURNS event_trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;


--
-- Name: set_support_ticket_status(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_support_ticket_status(p_ticket_id uuid, p_status text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF NOT public.lc_staff() THEN
    RAISE EXCEPTION 'Only support staff can change ticket status.';
  END IF;
  IF p_status NOT IN ('new','open','pending','resolved','closed') THEN
    RAISE EXCEPTION 'Unknown status: %', p_status;
  END IF;
  UPDATE public.support_tickets SET status = p_status, staff_read_at = now()
  WHERE id = p_ticket_id;
END $$;


--
-- Name: update_app_settings_timestamp(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_app_settings_timestamp() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;


--
-- Name: update_landing_content_timestamp(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_landing_content_timestamp() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;


--
-- Name: update_updated_at_column(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_updated_at_column() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ad_stats_cache; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ad_stats_cache (
    ad_id uuid NOT NULL,
    stats jsonb NOT NULL,
    fetched_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: ad_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ad_settings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ad_type text NOT NULL,
    is_enabled boolean DEFAULT false,
    ad_code text DEFAULT ''::text,
    placement text DEFAULT ''::text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    provider text DEFAULT 'adsterra'::text NOT NULL
);


--
-- Name: admin_login_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_login_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    email text NOT NULL,
    attempt_type text DEFAULT 'password'::text NOT NULL,
    is_successful boolean DEFAULT false NOT NULL,
    ip_address text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: admin_totp_secrets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_totp_secrets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    secret_encrypted text NOT NULL,
    is_verified boolean DEFAULT false NOT NULL,
    backup_codes text[],
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    locked_until timestamp with time zone,
    failed_attempts integer DEFAULT 0 NOT NULL
);


--
-- Name: ads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ads (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    creator_id uuid NOT NULL,
    tiktok_post_url text NOT NULL,
    task_type public.task_type NOT NULL,
    required_completions integer DEFAULT 10 NOT NULL,
    completed_count integer DEFAULT 0 NOT NULL,
    points_per_task integer DEFAULT 10 NOT NULL,
    screenshot_example_url text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    video_description text,
    comment_keywords text[]
);


--
-- Name: ai_config; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ai_config (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    provider text NOT NULL,
    is_enabled boolean DEFAULT false NOT NULL,
    is_default boolean DEFAULT false NOT NULL,
    api_key_set boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ai_config_provider_check CHECK ((provider = ANY (ARRAY['gemini'::text, 'openai'::text])))
);


--
-- Name: ai_prompts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ai_prompts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    task_type text NOT NULL,
    prompt_name text NOT NULL,
    prompt_content text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    confidence_threshold integer DEFAULT 70 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: allowed_email_domains; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.allowed_email_domains (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    domain text NOT NULL,
    is_enabled boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: analytics_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analytics_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    event_type text NOT NULL,
    user_id uuid,
    path text,
    ad_type text,
    provider text,
    session_id text,
    referrer text,
    user_agent text,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT analytics_events_event_type_check CHECK ((event_type = ANY (ARRAY['page_view'::text, 'login'::text, 'signup'::text, 'click'::text, 'ad_impression'::text, 'ad_click'::text])))
);


--
-- Name: announcements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.announcements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    message text NOT NULL,
    type text DEFAULT 'announcement'::text NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    audience text DEFAULT 'all'::text NOT NULL,
    show_in_dashboard boolean DEFAULT false NOT NULL,
    starts_at timestamp with time zone,
    ends_at timestamp with time zone,
    sent_at timestamp with time zone,
    recipient_count integer DEFAULT 0 NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT announcements_audience_check CHECK ((audience = ANY (ARRAY['all'::text, 'active'::text, 'banned'::text]))),
    CONSTRAINT announcements_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'sent'::text]))),
    CONSTRAINT announcements_type_check CHECK ((type = ANY (ARRAY['announcement'::text, 'info'::text, 'warning'::text, 'promotion'::text])))
);


--
-- Name: app_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_settings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    app_name text DEFAULT 'TikPoints'::text,
    app_description text DEFAULT 'Earn points by engaging with TikTok content'::text,
    meta_title text DEFAULT 'TikPoints - TikTok Engagement Exchange'::text,
    meta_description text DEFAULT 'The leading platform for TikTok engagement exchange. Earn and advertise smarter.'::text,
    logo_url text,
    favicon_url text,
    primary_color text DEFAULT '#ec4899'::text,
    accent_color text DEFAULT '#06b6d4'::text,
    platform_name text DEFAULT 'TikTok'::text,
    platform_username_label text DEFAULT 'TikTok Username'::text,
    platform_display_name_label text DEFAULT 'TikTok Display Name'::text,
    points_name text DEFAULT 'TikPoints'::text,
    points_short_name text DEFAULT 'pts'::text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    social_links jsonb DEFAULT '{"tiktok": "", "twitter": "", "youtube": "", "facebook": "", "instagram": ""}'::jsonb,
    community_link text DEFAULT ''::text,
    community_label text DEFAULT 'Community'::text,
    support_email text DEFAULT ''::text,
    pwa_icon_url text,
    live_chat_welcome text
);


--
-- Name: chat_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.chat_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    moderator_id uuid,
    message text NOT NULL,
    is_from_user boolean DEFAULT true NOT NULL,
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: chat_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.chat_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    assigned_moderator_id uuid,
    subject text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone
);


--
-- Name: checkin_milestone_awards; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.checkin_milestone_awards (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    checkin_id uuid,
    checkin_date date NOT NULL,
    milestone_id uuid,
    cycle_start_date date NOT NULL,
    streak_length integer NOT NULL,
    reward_amount integer NOT NULL,
    idempotency_key text NOT NULL,
    transaction_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: checkin_milestones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.checkin_milestones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    streak_length integer NOT NULL,
    reward_amount integer NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT checkin_milestones_length_positive CHECK ((streak_length > 0)),
    CONSTRAINT checkin_milestones_reward_positive CHECK ((reward_amount > 0))
);


--
-- Name: daily_checkins; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.daily_checkins (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    checkin_date date DEFAULT ((now() AT TIME ZONE 'utc'::text))::date NOT NULL,
    streak_length integer DEFAULT 1 NOT NULL,
    reward_amount integer DEFAULT 0 NOT NULL,
    reward_credited boolean DEFAULT false NOT NULL,
    transaction_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: email_campaigns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_campaigns (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    subject text NOT NULL,
    body_html text NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    audience text DEFAULT 'all'::text NOT NULL,
    recipient_count integer DEFAULT 0 NOT NULL,
    last_error text,
    sent_at timestamp with time zone,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT email_campaigns_audience_check CHECK ((audience = ANY (ARRAY['all'::text, 'active'::text, 'verified'::text]))),
    CONSTRAINT email_campaigns_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'sending'::text, 'sent'::text, 'failed'::text])))
);


--
-- Name: email_deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_deliveries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    "to" text NOT NULL,
    subject text DEFAULT ''::text NOT NULL,
    template_key text,
    status text DEFAULT 'pending'::text NOT NULL,
    error text,
    opened_at timestamp with time zone,
    idempotency_key text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT email_deliveries_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'sent'::text, 'failed'::text])))
);


--
-- Name: email_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_templates (
    key text NOT NULL,
    subject text DEFAULT ''::text NOT NULL,
    body_html text DEFAULT ''::text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: email_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_verifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email text NOT NULL,
    user_id uuid,
    code text NOT NULL,
    verification_type text DEFAULT 'code'::text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    verified_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT email_verifications_verification_type_check CHECK ((verification_type = ANY (ARRAY['code'::text, 'link'::text, 'password_reset'::text])))
);


--
-- Name: follow_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.follow_verifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    submission_id uuid NOT NULL,
    ad_id uuid NOT NULL,
    user_id uuid NOT NULL,
    advertiser_tiktok_username text NOT NULL,
    performer_tiktok_username text NOT NULL,
    initial_check_passed boolean DEFAULT false NOT NULL,
    delay_check_passed boolean,
    initial_check_at timestamp with time zone,
    delay_check_at timestamp with time zone,
    scheduled_delay_check timestamp with time zone,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: generated_comments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.generated_comments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ad_id uuid NOT NULL,
    user_id uuid NOT NULL,
    comment_text text NOT NULL,
    is_used boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: landing_content; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.landing_content (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    section_key text NOT NULL,
    title text,
    subtitle text,
    content text,
    image_url text,
    button_text text,
    button_url text,
    is_visible boolean DEFAULT true NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: leaderboard_awards; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.leaderboard_awards (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    period text NOT NULL,
    period_start date NOT NULL,
    rank integer NOT NULL,
    user_id uuid NOT NULL,
    reward_points integer DEFAULT 0 NOT NULL,
    idempotency_key text NOT NULL,
    awarded_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT leaderboard_awards_period_check CHECK ((period = ANY (ARRAY['daily'::text, 'weekly'::text, 'monthly'::text, 'referral'::text])))
);


--
-- Name: leaderboard_rewards; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.leaderboard_rewards (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    period text NOT NULL,
    rank integer NOT NULL,
    reward_points integer DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT leaderboard_rewards_period_check CHECK ((period = ANY (ARRAY['daily'::text, 'weekly'::text, 'monthly'::text, 'referral'::text]))),
    CONSTRAINT leaderboard_rewards_rank_check CHECK (((rank >= 1) AND (rank <= 10)))
);


--
-- Name: moderator_activity_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.moderator_activity_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    moderator_id uuid NOT NULL,
    action text NOT NULL,
    target_type text,
    target_id text,
    details jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: moderator_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.moderator_permissions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    pages text[] DEFAULT '{}'::text[] NOT NULL,
    can_manage_chat boolean DEFAULT true NOT NULL,
    can_review_submissions boolean DEFAULT false NOT NULL,
    can_manage_users boolean DEFAULT false NOT NULL,
    is_suspended boolean DEFAULT false NOT NULL,
    suspended_at timestamp with time zone,
    suspend_reason text,
    invited_at timestamp with time zone DEFAULT now() NOT NULL,
    invited_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: notification_preferences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_preferences (
    user_id uuid NOT NULL,
    in_app jsonb DEFAULT '{}'::jsonb NOT NULL,
    email jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    type text NOT NULL,
    title text NOT NULL,
    message text NOT NULL,
    is_read boolean DEFAULT false NOT NULL,
    reference_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT notifications_type_check CHECK ((type = ANY (ARRAY['task_approved'::text, 'task_rejected'::text, 'task_completed'::text, 'points_earned'::text, 'points_spent'::text, 'admin_credit'::text, 'admin_debit'::text, 'announcement'::text, 'feature_update'::text, 'warning'::text, 'info'::text, 'checkin'::text, 'checkin_milestone'::text, 'raid'::text, 'raid_reminder'::text, 'leaderboard'::text, 'referral'::text, 'wallet'::text, 'promotion'::text])))
);


--
-- Name: platform_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_settings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    key text NOT NULL,
    value jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: post_boosts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.post_boosts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ad_id uuid NOT NULL,
    creator_id uuid NOT NULL,
    plan_days integer NOT NULL,
    multiplier numeric DEFAULT 3.0 NOT NULL,
    price integer DEFAULT 0 NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    starts_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT post_boosts_plan_days_check CHECK ((plan_days = ANY (ARRAY[1, 3, 7]))),
    CONSTRAINT post_boosts_status_check CHECK ((status = ANY (ARRAY['active'::text, 'expired'::text])))
);


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    email text NOT NULL,
    first_name text,
    last_name text,
    tiktok_username text DEFAULT 'pending_username'::text NOT NULL,
    country text,
    avatar_url text,
    tik_points integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    is_banned boolean DEFAULT false,
    banned_at timestamp with time zone,
    ban_reason text,
    referral_code text,
    referred_by uuid
);


--
-- Name: raid_participations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raid_participations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    session_id uuid NOT NULL,
    user_id uuid NOT NULL,
    status text DEFAULT 'joined'::text NOT NULL,
    points_awarded integer DEFAULT 0 NOT NULL,
    joined_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    CONSTRAINT raid_participations_status_check CHECK ((status = ANY (ARRAY['joined'::text, 'verified'::text, 'completed'::text])))
);


--
-- Name: raid_posts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raid_posts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    post_url text NOT NULL,
    post_date date DEFAULT ((now() AT TIME ZONE 'utc'::text))::date NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    viewed_by uuid,
    viewed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT raid_posts_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'viewed'::text, 'added'::text])))
);


--
-- Name: raid_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raid_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    raid_link text,
    post_window_start timestamp with time zone,
    post_window_end timestamp with time zone,
    raid_start timestamp with time zone,
    raid_end timestamp with time zone,
    reminder_every_minutes integer DEFAULT 10 NOT NULL,
    reminder_buffer_minutes integer DEFAULT 30 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: raid_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raid_verifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    session_id uuid NOT NULL,
    raid_post_id uuid NOT NULL,
    comments_scanned integer DEFAULT 0 NOT NULL,
    matched_users integer DEFAULT 0 NOT NULL,
    credited_users integer DEFAULT 0 NOT NULL,
    reward_points integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: referral_commissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.referral_commissions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    referrer_id uuid NOT NULL,
    referred_id uuid NOT NULL,
    transaction_id uuid NOT NULL,
    purchase_amount integer NOT NULL,
    commission_percentage numeric(5,2) NOT NULL,
    commission_points integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: referrals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.referrals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    referrer_id uuid NOT NULL,
    referred_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: sliding_banners; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sliding_banners (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    message text,
    is_active boolean DEFAULT true NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    image_url text,
    link_url text,
    CONSTRAINT sliding_banners_content_check CHECK ((((image_url IS NOT NULL) AND (length(image_url) > 0)) OR ((message IS NOT NULL) AND (length(btrim(message)) > 0))))
);


--
-- Name: smtp_config; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.smtp_config (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    host text NOT NULL,
    port integer DEFAULT 587 NOT NULL,
    username text NOT NULL,
    password_set boolean DEFAULT false NOT NULL,
    from_name text DEFAULT 'TikPoints'::text NOT NULL,
    from_email text NOT NULL,
    is_enabled boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    smtp_password text
);


--
-- Name: support_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ticket_id uuid NOT NULL,
    message text,
    is_staff boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    user_id uuid,
    body text DEFAULT ''::text NOT NULL,
    attachment_path text,
    attachment_name text,
    attachment_type text,
    attachment_size bigint
);


--
-- Name: support_tickets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    read_at timestamp with time zone,
    ticket_id uuid,
    subject text,
    assigned_to uuid,
    user_read_at timestamp with time zone,
    staff_read_at timestamp with time zone
);


--
-- Name: task_verification_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.task_verification_snapshots (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    ad_id uuid NOT NULL,
    baseline_stats jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: task_submissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.task_submissions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ad_id uuid NOT NULL,
    user_id uuid NOT NULL,
    screenshot_urls text[] DEFAULT '{}'::text[] NOT NULL,
    status public.task_status DEFAULT 'pending'::public.task_status NOT NULL,
    ai_analysis jsonb,
    points_awarded integer,
    admin_notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: transactions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.transactions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    amount integer NOT NULL,
    type text NOT NULL,
    description text,
    reference_id text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: user_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_roles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    role public.app_role DEFAULT 'user'::public.app_role NOT NULL
);


--
-- Name: ad_settings ad_settings_ad_type_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_settings
    ADD CONSTRAINT ad_settings_ad_type_key UNIQUE (ad_type);


--
-- Name: ad_settings ad_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_settings
    ADD CONSTRAINT ad_settings_pkey PRIMARY KEY (id);


--
-- Name: admin_login_attempts admin_login_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_login_attempts
    ADD CONSTRAINT admin_login_attempts_pkey PRIMARY KEY (id);


--
-- Name: admin_totp_secrets admin_totp_secrets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_totp_secrets
    ADD CONSTRAINT admin_totp_secrets_pkey PRIMARY KEY (id);


--
-- Name: admin_totp_secrets admin_totp_secrets_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_totp_secrets
    ADD CONSTRAINT admin_totp_secrets_user_id_key UNIQUE (user_id);


--
-- Name: ads ads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ads
    ADD CONSTRAINT ads_pkey PRIMARY KEY (id);


--
-- Name: ai_config ai_config_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_config
    ADD CONSTRAINT ai_config_pkey PRIMARY KEY (id);


--
-- Name: ai_config ai_config_provider_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_config
    ADD CONSTRAINT ai_config_provider_key UNIQUE (provider);


--
-- Name: ai_prompts ai_prompts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_prompts
    ADD CONSTRAINT ai_prompts_pkey PRIMARY KEY (id);


--
-- Name: ai_prompts ai_prompts_task_type_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_prompts
    ADD CONSTRAINT ai_prompts_task_type_key UNIQUE (task_type);


--
-- Name: allowed_email_domains allowed_email_domains_domain_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.allowed_email_domains
    ADD CONSTRAINT allowed_email_domains_domain_key UNIQUE (domain);


--
-- Name: allowed_email_domains allowed_email_domains_domain_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.allowed_email_domains
    ADD CONSTRAINT allowed_email_domains_domain_unique UNIQUE (domain);


--
-- Name: allowed_email_domains allowed_email_domains_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.allowed_email_domains
    ADD CONSTRAINT allowed_email_domains_pkey PRIMARY KEY (id);


--
-- Name: announcements announcements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.announcements
    ADD CONSTRAINT announcements_pkey PRIMARY KEY (id);


--
-- Name: app_settings app_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_settings
    ADD CONSTRAINT app_settings_pkey PRIMARY KEY (id);


--
-- Name: chat_messages chat_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_pkey PRIMARY KEY (id);


--
-- Name: chat_sessions chat_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_sessions
    ADD CONSTRAINT chat_sessions_pkey PRIMARY KEY (id);


--
-- Name: chat_sessions chat_sessions_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_sessions
    ADD CONSTRAINT chat_sessions_user_id_key UNIQUE (user_id);


--
-- Name: checkin_milestone_awards checkin_milestone_awards_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestone_awards
    ADD CONSTRAINT checkin_milestone_awards_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: checkin_milestone_awards checkin_milestone_awards_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestone_awards
    ADD CONSTRAINT checkin_milestone_awards_pkey PRIMARY KEY (id);


--
-- Name: checkin_milestones checkin_milestones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestones
    ADD CONSTRAINT checkin_milestones_pkey PRIMARY KEY (id);


--
-- Name: checkin_milestones checkin_milestones_streak_length_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestones
    ADD CONSTRAINT checkin_milestones_streak_length_key UNIQUE (streak_length);


--
-- Name: daily_checkins daily_checkins_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_checkins
    ADD CONSTRAINT daily_checkins_pkey PRIMARY KEY (id);


--
-- Name: daily_checkins daily_checkins_user_id_checkin_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_checkins
    ADD CONSTRAINT daily_checkins_user_id_checkin_date_key UNIQUE (user_id, checkin_date);


--
-- Name: email_campaigns email_campaigns_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_campaigns
    ADD CONSTRAINT email_campaigns_pkey PRIMARY KEY (id);


--
-- Name: email_deliveries email_deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_deliveries
    ADD CONSTRAINT email_deliveries_pkey PRIMARY KEY (id);


--
-- Name: email_templates email_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_templates
    ADD CONSTRAINT email_templates_pkey PRIMARY KEY (key);


--
-- Name: email_verifications email_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_verifications
    ADD CONSTRAINT email_verifications_pkey PRIMARY KEY (id);


--
-- Name: follow_verifications follow_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.follow_verifications
    ADD CONSTRAINT follow_verifications_pkey PRIMARY KEY (id);


--
-- Name: generated_comments generated_comments_ad_id_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_comments
    ADD CONSTRAINT generated_comments_ad_id_user_id_key UNIQUE (ad_id, user_id);


--
-- Name: generated_comments generated_comments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_comments
    ADD CONSTRAINT generated_comments_pkey PRIMARY KEY (id);


--
-- Name: landing_content landing_content_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.landing_content
    ADD CONSTRAINT landing_content_pkey PRIMARY KEY (id);


--
-- Name: landing_content landing_content_section_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.landing_content
    ADD CONSTRAINT landing_content_section_key_key UNIQUE (section_key);


--
-- Name: leaderboard_awards leaderboard_awards_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leaderboard_awards
    ADD CONSTRAINT leaderboard_awards_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: leaderboard_awards leaderboard_awards_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leaderboard_awards
    ADD CONSTRAINT leaderboard_awards_pkey PRIMARY KEY (id);


--
-- Name: leaderboard_rewards leaderboard_rewards_period_rank_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leaderboard_rewards
    ADD CONSTRAINT leaderboard_rewards_period_rank_key UNIQUE (period, rank);


--
-- Name: leaderboard_rewards leaderboard_rewards_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leaderboard_rewards
    ADD CONSTRAINT leaderboard_rewards_pkey PRIMARY KEY (id);


--
-- Name: moderator_activity_logs moderator_activity_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moderator_activity_logs
    ADD CONSTRAINT moderator_activity_logs_pkey PRIMARY KEY (id);


--
-- Name: moderator_permissions moderator_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moderator_permissions
    ADD CONSTRAINT moderator_permissions_pkey PRIMARY KEY (id);


--
-- Name: moderator_permissions moderator_permissions_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moderator_permissions
    ADD CONSTRAINT moderator_permissions_user_id_key UNIQUE (user_id);


--
-- Name: notification_preferences notification_preferences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_preferences
    ADD CONSTRAINT notification_preferences_pkey PRIMARY KEY (user_id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: platform_settings platform_settings_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_settings
    ADD CONSTRAINT platform_settings_key_key UNIQUE (key);


--
-- Name: platform_settings platform_settings_key_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_settings
    ADD CONSTRAINT platform_settings_key_unique UNIQUE (key);


--
-- Name: platform_settings platform_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_settings
    ADD CONSTRAINT platform_settings_pkey PRIMARY KEY (id);


--
-- Name: post_boosts post_boosts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.post_boosts
    ADD CONSTRAINT post_boosts_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_referral_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_referral_code_key UNIQUE (referral_code);


--
-- Name: profiles profiles_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_user_id_key UNIQUE (user_id);


--
-- Name: raid_participations raid_participations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_participations
    ADD CONSTRAINT raid_participations_pkey PRIMARY KEY (id);


--
-- Name: raid_participations raid_participations_session_id_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_participations
    ADD CONSTRAINT raid_participations_session_id_user_id_key UNIQUE (session_id, user_id);


--
-- Name: raid_posts raid_posts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_posts
    ADD CONSTRAINT raid_posts_pkey PRIMARY KEY (id);


--
-- Name: raid_posts raid_posts_user_id_post_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_posts
    ADD CONSTRAINT raid_posts_user_id_post_date_key UNIQUE (user_id, post_date);


--
-- Name: raid_sessions raid_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_sessions
    ADD CONSTRAINT raid_sessions_pkey PRIMARY KEY (id);


--
-- Name: referral_commissions referral_commissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_commissions
    ADD CONSTRAINT referral_commissions_pkey PRIMARY KEY (id);


--
-- Name: referral_commissions referral_commissions_transaction_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_commissions
    ADD CONSTRAINT referral_commissions_transaction_id_key UNIQUE (transaction_id);


--
-- Name: referrals referrals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_pkey PRIMARY KEY (id);


--
-- Name: referrals referrals_referred_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_referred_id_key UNIQUE (referred_id);


--
-- Name: analytics_events analytics_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analytics_events
    ADD CONSTRAINT analytics_events_pkey PRIMARY KEY (id);


--
-- Name: ad_stats_cache ad_stats_cache_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_stats_cache
    ADD CONSTRAINT ad_stats_cache_pkey PRIMARY KEY (ad_id);


--
-- Name: raid_verifications raid_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_verifications
    ADD CONSTRAINT raid_verifications_pkey PRIMARY KEY (id);


--
-- Name: raid_verifications raid_verifications_raid_post_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_verifications
    ADD CONSTRAINT raid_verifications_raid_post_id_key UNIQUE (raid_post_id);


--
-- Name: task_verification_snapshots task_verification_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_verification_snapshots
    ADD CONSTRAINT task_verification_snapshots_pkey PRIMARY KEY (id);


--
-- Name: task_verification_snapshots task_verification_snapshots_user_id_ad_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_verification_snapshots
    ADD CONSTRAINT task_verification_snapshots_user_id_ad_id_key UNIQUE (user_id, ad_id);


--
-- Name: sliding_banners sliding_banners_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sliding_banners
    ADD CONSTRAINT sliding_banners_pkey PRIMARY KEY (id);


--
-- Name: smtp_config smtp_config_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.smtp_config
    ADD CONSTRAINT smtp_config_pkey PRIMARY KEY (id);


--
-- Name: support_messages support_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_pkey PRIMARY KEY (id);


--
-- Name: support_tickets support_tickets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_pkey PRIMARY KEY (id);


--
-- Name: task_submissions task_submissions_ad_id_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_submissions
    ADD CONSTRAINT task_submissions_ad_id_user_id_key UNIQUE (ad_id, user_id);


--
-- Name: task_submissions task_submissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_submissions
    ADD CONSTRAINT task_submissions_pkey PRIMARY KEY (id);


--
-- Name: transactions transactions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_pkey PRIMARY KEY (id);


--
-- Name: transactions transactions_reference_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_reference_id_key UNIQUE (reference_id);


--
-- Name: transactions transactions_reference_id_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_reference_id_unique UNIQUE (reference_id);


--
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_user_id_role_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_role_key UNIQUE (user_id, role);


--
-- Name: announcements_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX announcements_created_at_idx ON public.announcements USING btree (created_at DESC);


--
-- Name: announcements_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX announcements_status_idx ON public.announcements USING btree (status);


--
-- Name: checkin_ma_checkin_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX checkin_ma_checkin_idx ON public.checkin_milestone_awards USING btree (checkin_id);


--
-- Name: checkin_ma_user_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX checkin_ma_user_idx ON public.checkin_milestone_awards USING btree (user_id, created_at DESC);


--
-- Name: daily_checkins_user_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX daily_checkins_user_date_idx ON public.daily_checkins USING btree (user_id, checkin_date DESC);


--
-- Name: email_campaigns_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX email_campaigns_created_at_idx ON public.email_campaigns USING btree (created_at DESC);


--
-- Name: email_deliveries_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX email_deliveries_created_at_idx ON public.email_deliveries USING btree (created_at DESC);


--
-- Name: email_deliveries_idempotency_key_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX email_deliveries_idempotency_key_idx ON public.email_deliveries USING btree (idempotency_key) WHERE (idempotency_key IS NOT NULL);


--
-- Name: email_deliveries_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX email_deliveries_status_idx ON public.email_deliveries USING btree (status);


--
-- Name: idx_admin_login_attempts_email_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_admin_login_attempts_email_time ON public.admin_login_attempts USING btree (email, created_at);


--
-- Name: idx_admin_login_attempts_user_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_admin_login_attempts_user_time ON public.admin_login_attempts USING btree (user_id, created_at);


--
-- Name: idx_allowed_email_domains_domain; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_allowed_email_domains_domain ON public.allowed_email_domains USING btree (domain);


--
-- Name: idx_allowed_email_domains_enabled; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_allowed_email_domains_enabled ON public.allowed_email_domains USING btree (is_enabled);


--
-- Name: idx_moderator_activity_moderator; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_moderator_activity_moderator ON public.moderator_activity_logs USING btree (moderator_id, created_at);


--
-- Name: idx_notifications_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_notifications_created_at ON public.notifications USING btree (created_at DESC);


--
-- Name: idx_notifications_is_read; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_notifications_is_read ON public.notifications USING btree (user_id, is_read);


--
-- Name: idx_notifications_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_notifications_user_id ON public.notifications USING btree (user_id);


--
-- Name: idx_profiles_referral_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_profiles_referral_code ON public.profiles USING btree (referral_code);


--
-- Name: idx_support_messages_ticket; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_messages_ticket ON public.support_messages USING btree (ticket_id);


--
-- Name: idx_support_tickets_updated; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_tickets_updated ON public.support_tickets USING btree (updated_at DESC);


--
-- Name: idx_support_tickets_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_tickets_user ON public.support_tickets USING btree (user_id);


--
-- Name: post_boosts_active_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX post_boosts_active_idx ON public.post_boosts USING btree (status, expires_at);


--
-- Name: raid_part_session_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX raid_part_session_idx ON public.raid_participations USING btree (session_id);


--
-- Name: raid_posts_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX raid_posts_date_idx ON public.raid_posts USING btree (post_date DESC);


--
-- Name: raid_sessions_active_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX raid_sessions_active_idx ON public.raid_sessions USING btree (is_active, created_at DESC);


--
-- Name: analytics_events_ad_type_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analytics_events_ad_type_idx ON public.analytics_events USING btree (ad_type, created_at DESC);


--
-- Name: task_verification_snapshots_user_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX task_verification_snapshots_user_idx ON public.task_verification_snapshots USING btree (user_id);


--
-- Name: raid_verifications_session_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX raid_verifications_session_idx ON public.raid_verifications USING btree (session_id);


--
-- Name: analytics_events_created_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analytics_events_created_idx ON public.analytics_events USING btree (created_at DESC);


--
-- Name: analytics_events_session_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analytics_events_session_idx ON public.analytics_events USING btree (session_id);


--
-- Name: analytics_events_type_created_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analytics_events_type_created_idx ON public.analytics_events USING btree (event_type, created_at DESC);


--
-- Name: sliding_banners_active_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sliding_banners_active_idx ON public.sliding_banners USING btree (is_active, created_at DESC);


--
-- Name: support_tickets trg_support_tickets_touch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_support_tickets_touch BEFORE UPDATE ON public.support_tickets FOR EACH ROW EXECUTE FUNCTION public.lc_touch_updated_at();


--
-- Name: ad_settings update_ad_settings_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_ad_settings_updated_at BEFORE UPDATE ON public.ad_settings FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: admin_totp_secrets update_admin_totp_secrets_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_admin_totp_secrets_updated_at BEFORE UPDATE ON public.admin_totp_secrets FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: ads update_ads_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_ads_updated_at BEFORE UPDATE ON public.ads FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: ai_config update_ai_config_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_ai_config_updated_at BEFORE UPDATE ON public.ai_config FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: ai_prompts update_ai_prompts_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_ai_prompts_updated_at BEFORE UPDATE ON public.ai_prompts FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: announcements update_announcements_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_announcements_updated_at BEFORE UPDATE ON public.announcements FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: app_settings update_app_settings_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_app_settings_updated_at BEFORE UPDATE ON public.app_settings FOR EACH ROW EXECUTE FUNCTION public.update_app_settings_timestamp();


--
-- Name: email_campaigns update_email_campaigns_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_email_campaigns_updated_at BEFORE UPDATE ON public.email_campaigns FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: email_templates update_email_templates_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_email_templates_updated_at BEFORE UPDATE ON public.email_templates FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: landing_content update_landing_content_timestamp; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_landing_content_timestamp BEFORE UPDATE ON public.landing_content FOR EACH ROW EXECUTE FUNCTION public.update_landing_content_timestamp();


--
-- Name: moderator_permissions update_moderator_permissions_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_moderator_permissions_updated_at BEFORE UPDATE ON public.moderator_permissions FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: profiles update_profiles_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: task_submissions update_task_submissions_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_task_submissions_updated_at BEFORE UPDATE ON public.task_submissions FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: admin_totp_secrets admin_totp_secrets_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_totp_secrets
    ADD CONSTRAINT admin_totp_secrets_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: ads ads_creator_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ads
    ADD CONSTRAINT ads_creator_id_fkey FOREIGN KEY (creator_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: announcements announcements_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.announcements
    ADD CONSTRAINT announcements_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: checkin_milestone_awards checkin_milestone_awards_checkin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestone_awards
    ADD CONSTRAINT checkin_milestone_awards_checkin_id_fkey FOREIGN KEY (checkin_id) REFERENCES public.daily_checkins(id) ON DELETE CASCADE;


--
-- Name: checkin_milestone_awards checkin_milestone_awards_milestone_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestone_awards
    ADD CONSTRAINT checkin_milestone_awards_milestone_id_fkey FOREIGN KEY (milestone_id) REFERENCES public.checkin_milestones(id) ON DELETE CASCADE;


--
-- Name: checkin_milestone_awards checkin_milestone_awards_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkin_milestone_awards
    ADD CONSTRAINT checkin_milestone_awards_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: daily_checkins daily_checkins_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_checkins
    ADD CONSTRAINT daily_checkins_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: email_campaigns email_campaigns_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_campaigns
    ADD CONSTRAINT email_campaigns_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: follow_verifications follow_verifications_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.follow_verifications
    ADD CONSTRAINT follow_verifications_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id);


--
-- Name: generated_comments generated_comments_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_comments
    ADD CONSTRAINT generated_comments_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id);


--
-- Name: leaderboard_awards leaderboard_awards_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leaderboard_awards
    ADD CONSTRAINT leaderboard_awards_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: moderator_permissions moderator_permissions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moderator_permissions
    ADD CONSTRAINT moderator_permissions_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: notification_preferences notification_preferences_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_preferences
    ADD CONSTRAINT notification_preferences_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: post_boosts post_boosts_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.post_boosts
    ADD CONSTRAINT post_boosts_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id) ON DELETE CASCADE;


--
-- Name: post_boosts post_boosts_creator_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.post_boosts
    ADD CONSTRAINT post_boosts_creator_id_fkey FOREIGN KEY (creator_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_referred_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_referred_by_fkey FOREIGN KEY (referred_by) REFERENCES public.profiles(id);


--
-- Name: profiles profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: raid_participations raid_participations_session_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_participations
    ADD CONSTRAINT raid_participations_session_id_fkey FOREIGN KEY (session_id) REFERENCES public.raid_sessions(id) ON DELETE CASCADE;


--
-- Name: raid_participations raid_participations_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_participations
    ADD CONSTRAINT raid_participations_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: raid_posts raid_posts_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_posts
    ADD CONSTRAINT raid_posts_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: raid_posts raid_posts_viewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_posts
    ADD CONSTRAINT raid_posts_viewed_by_fkey FOREIGN KEY (viewed_by) REFERENCES auth.users(id);


--
-- Name: referral_commissions referral_commissions_referred_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_commissions
    ADD CONSTRAINT referral_commissions_referred_id_fkey FOREIGN KEY (referred_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: referral_commissions referral_commissions_referrer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_commissions
    ADD CONSTRAINT referral_commissions_referrer_id_fkey FOREIGN KEY (referrer_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: referral_commissions referral_commissions_transaction_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_commissions
    ADD CONSTRAINT referral_commissions_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES public.transactions(id) ON DELETE CASCADE;


--
-- Name: referrals referrals_referred_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_referred_id_fkey FOREIGN KEY (referred_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: referrals referrals_referrer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_referrer_id_fkey FOREIGN KEY (referrer_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: ad_stats_cache ad_stats_cache_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_stats_cache
    ADD CONSTRAINT ad_stats_cache_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id) ON DELETE CASCADE NOT VALID;


--
-- Name: raid_verifications raid_verifications_raid_post_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_verifications
    ADD CONSTRAINT raid_verifications_raid_post_id_fkey FOREIGN KEY (raid_post_id) REFERENCES public.raid_posts(id) ON DELETE CASCADE NOT VALID;


--
-- Name: raid_verifications raid_verifications_session_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raid_verifications
    ADD CONSTRAINT raid_verifications_session_id_fkey FOREIGN KEY (session_id) REFERENCES public.raid_sessions(id) ON DELETE CASCADE NOT VALID;


--
-- Name: task_verification_snapshots task_verification_snapshots_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_verification_snapshots
    ADD CONSTRAINT task_verification_snapshots_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id) ON DELETE CASCADE NOT VALID;


--
-- Name: task_verification_snapshots task_verification_snapshots_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_verification_snapshots
    ADD CONSTRAINT task_verification_snapshots_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE NOT VALID;


--
-- Name: analytics_events analytics_events_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analytics_events
    ADD CONSTRAINT analytics_events_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: sliding_banners sliding_banners_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sliding_banners
    ADD CONSTRAINT sliding_banners_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);


--
-- Name: support_messages support_messages_ticket_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES public.support_tickets(id) ON DELETE CASCADE;


--
-- Name: support_messages support_messages_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);


--
-- Name: support_tickets support_tickets_assigned_to_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_assigned_to_fkey FOREIGN KEY (assigned_to) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: support_tickets support_tickets_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);


--
-- Name: task_submissions task_submissions_ad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_submissions
    ADD CONSTRAINT task_submissions_ad_id_fkey FOREIGN KEY (ad_id) REFERENCES public.ads(id) ON DELETE CASCADE;


--
-- Name: task_submissions task_submissions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.task_submissions
    ADD CONSTRAINT task_submissions_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: transactions transactions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: user_roles user_roles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: task_submissions Ad creators can view submissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Ad creators can view submissions" ON public.task_submissions FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.ads
  WHERE ((ads.id = task_submissions.ad_id) AND (ads.creator_id = auth.uid())))));


--
-- Name: email_templates Admins and moderators can insert email templates; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can insert email templates" ON public.email_templates FOR INSERT TO authenticated WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_deliveries Admins and moderators can read email deliveries; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can read email deliveries" ON public.email_deliveries FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_templates Admins and moderators can read email templates; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can read email templates" ON public.email_templates FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_templates Admins and moderators can update email templates; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can update email templates" ON public.email_templates FOR UPDATE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role))) WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: ai_config Admins can manage AI config; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage AI config" ON public.ai_config USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: smtp_config Admins can manage SMTP config; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage SMTP config" ON public.smtp_config USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: ad_settings Admins can manage ad settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage ad settings" ON public.ad_settings USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: ads Admins can manage all ads; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage all ads" ON public.ads USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: analytics_events Admins and moderators can read analytics events; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can read analytics events" ON public.analytics_events FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: ad_stats_cache "Anyone can read ad stats cache"; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read ad stats cache" ON public.ad_stats_cache FOR SELECT TO anon, authenticated USING (true);


--
-- Name: raid_verifications "Admins and moderators can read raid verifications"; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can read raid verifications" ON public.raid_verifications FOR SELECT TO authenticated USING ((has_role(auth.uid(), 'admin'::app_role) OR has_role(auth.uid(), 'moderator'::app_role)));


--
-- Name: task_verification_snapshots "Users can manage own verification snapshots"; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can manage own verification snapshots" ON public.task_verification_snapshots TO authenticated USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));


--
-- Name: analytics_events Anyone can insert analytics events; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can insert analytics events" ON public.analytics_events FOR INSERT TO anon, authenticated WITH CHECK (true);


--
-- Name: task_submissions Admins can manage all submissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage all submissions" ON public.task_submissions USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: referral_commissions Admins can manage commissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage commissions" ON public.referral_commissions USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: allowed_email_domains Admins can manage domains; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage domains" ON public.allowed_email_domains USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: landing_content Admins can manage landing content; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage landing content" ON public.landing_content USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: moderator_permissions Admins can manage moderator permissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage moderator permissions" ON public.moderator_permissions USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: notifications Admins can manage notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage notifications" ON public.notifications USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: ai_prompts Admins can manage prompts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage prompts" ON public.ai_prompts USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: referrals Admins can manage referrals; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage referrals" ON public.referrals USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: user_roles Admins can manage roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage roles" ON public.user_roles USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: platform_settings Admins can manage settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can manage settings" ON public.platform_settings USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: app_settings Admins can update app settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can update app settings" ON public.app_settings FOR UPDATE USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: ai_config Admins can view AI config; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can view AI config" ON public.ai_config FOR SELECT USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: moderator_activity_logs Admins can view all activity; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can view all activity" ON public.moderator_activity_logs FOR SELECT USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: user_roles Admins can view all roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can view all roles" ON public.user_roles FOR SELECT USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: transactions Admins can view all transactions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can view all transactions" ON public.transactions FOR SELECT USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: admin_login_attempts Admins can view login attempts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins can view login attempts" ON public.admin_login_attempts FOR SELECT USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: announcements Anyone can read active announcements; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read active announcements" ON public.announcements FOR SELECT TO authenticated USING ((status = 'sent'::text));


--
-- Name: ai_prompts Anyone can read active prompts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read active prompts" ON public.ai_prompts FOR SELECT USING ((is_active = true));


--
-- Name: ad_settings Anyone can read ad settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read ad settings" ON public.ad_settings FOR SELECT USING (true);


--
-- Name: allowed_email_domains Anyone can read allowed domains; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read allowed domains" ON public.allowed_email_domains FOR SELECT USING (true);


--
-- Name: app_settings Anyone can read app settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read app settings" ON public.app_settings FOR SELECT USING (true);


--
-- Name: platform_settings Anyone can read settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can read settings" ON public.platform_settings FOR SELECT USING (true);


--
-- Name: ads Anyone can view active ads; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can view active ads" ON public.ads FOR SELECT USING (((is_active = true) OR (auth.uid() = creator_id)));


--
-- Name: landing_content Anyone can view landing content; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can view landing content" ON public.landing_content FOR SELECT USING ((is_visible = true));


--
-- Name: chat_messages Moderators can send messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Moderators can send messages" ON public.chat_messages FOR INSERT WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: chat_messages Moderators can update messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Moderators can update messages" ON public.chat_messages FOR UPDATE USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: moderator_activity_logs Moderators can view own activity; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Moderators can view own activity" ON public.moderator_activity_logs FOR SELECT USING ((auth.uid() = moderator_id));


--
-- Name: moderator_permissions Moderators can view own permissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Moderators can view own permissions" ON public.moderator_permissions FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: email_verifications Public insert for verification; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Public insert for verification" ON public.email_verifications FOR INSERT WITH CHECK (true);


--
-- Name: announcements Staff can delete announcements; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can delete announcements" ON public.announcements FOR DELETE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_campaigns Staff can delete email campaigns; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can delete email campaigns" ON public.email_campaigns FOR DELETE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: announcements Staff can insert announcements; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can insert announcements" ON public.announcements FOR INSERT TO authenticated WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_campaigns Staff can insert email campaigns; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can insert email campaigns" ON public.email_campaigns FOR INSERT TO authenticated WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: announcements Staff can read all announcements; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can read all announcements" ON public.announcements FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_campaigns Staff can read email campaigns; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can read email campaigns" ON public.email_campaigns FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: announcements Staff can update announcements; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can update announcements" ON public.announcements FOR UPDATE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role))) WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_campaigns Staff can update email campaigns; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Staff can update email campaigns" ON public.email_campaigns FOR UPDATE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role))) WITH CHECK ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: moderator_activity_logs System can insert activity; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert activity" ON public.moderator_activity_logs FOR INSERT WITH CHECK (true);


--
-- Name: generated_comments System can insert comments; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert comments" ON public.generated_comments FOR INSERT WITH CHECK (true);


--
-- Name: referral_commissions System can insert commissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert commissions" ON public.referral_commissions FOR INSERT WITH CHECK (true);


--
-- Name: notifications System can insert notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert notifications" ON public.notifications FOR INSERT WITH CHECK (true);


--
-- Name: referrals System can insert referrals; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert referrals" ON public.referrals FOR INSERT WITH CHECK (true);


--
-- Name: transactions System can insert transactions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert transactions" ON public.transactions FOR INSERT WITH CHECK (((auth.uid() = user_id) OR public.has_role(auth.uid(), 'admin'::public.app_role)));


--
-- Name: admin_totp_secrets System can manage TOTP secrets; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can manage TOTP secrets" ON public.admin_totp_secrets USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: follow_verifications System can manage follow verifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can manage follow verifications" ON public.follow_verifications USING (true);


--
-- Name: admin_login_attempts System can manage login attempts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can manage login attempts" ON public.admin_login_attempts USING (public.has_role(auth.uid(), 'admin'::public.app_role));


--
-- Name: ads Users can create ads; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can create ads" ON public.ads FOR INSERT WITH CHECK ((auth.uid() = creator_id));


--
-- Name: chat_sessions Users can create own chat session; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can create own chat session" ON public.chat_sessions FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: task_submissions Users can create submissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can create submissions" ON public.task_submissions FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: notifications Users can delete own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can delete own notifications" ON public.notifications FOR DELETE USING ((auth.uid() = user_id));


--
-- Name: profiles Users can insert own profile; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can insert own profile" ON public.profiles FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: chat_messages Users can send chat messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can send chat messages" ON public.chat_messages FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: ads Users can update own ads; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own ads" ON public.ads FOR UPDATE USING ((auth.uid() = creator_id));


--
-- Name: chat_sessions Users can update own chat session; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own chat session" ON public.chat_sessions FOR UPDATE USING (((auth.uid() = user_id) OR public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: notifications Users can update own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own notifications" ON public.notifications FOR UPDATE USING ((auth.uid() = user_id));


--
-- Name: profiles Users can update own profile; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own profile" ON public.profiles FOR UPDATE USING ((auth.uid() = user_id));


--
-- Name: profiles Admins and moderators can update profiles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admins and moderators can update profiles" ON public.profiles FOR UPDATE TO authenticated USING ((public.has_role(auth.uid(), 'admin'::app_role) OR public.has_role(auth.uid(), 'moderator'::app_role))) WITH CHECK ((public.has_role(auth.uid(), 'admin'::app_role) OR public.has_role(auth.uid(), 'moderator'::app_role)));


--
-- Name: profiles Users can view all profiles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view all profiles" ON public.profiles FOR SELECT USING (true);


--
-- Name: admin_totp_secrets Users can view own TOTP secret; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own TOTP secret" ON public.admin_totp_secrets FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: chat_messages Users can view own chat messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own chat messages" ON public.chat_messages FOR SELECT USING (((auth.uid() = user_id) OR public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: chat_sessions Users can view own chat session; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own chat session" ON public.chat_sessions FOR SELECT USING (((auth.uid() = user_id) OR public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: generated_comments Users can view own comments; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own comments" ON public.generated_comments FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: referral_commissions Users can view own commissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own commissions" ON public.referral_commissions FOR SELECT USING ((auth.uid() IN ( SELECT profiles.user_id
   FROM public.profiles
  WHERE (profiles.id = referral_commissions.referrer_id))));


--
-- Name: follow_verifications Users can view own follow verifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own follow verifications" ON public.follow_verifications FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: notifications Users can view own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own notifications" ON public.notifications FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: referrals Users can view own referrals; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own referrals" ON public.referrals FOR SELECT USING ((auth.uid() IN ( SELECT profiles.user_id
   FROM public.profiles
  WHERE (profiles.id = referrals.referrer_id))));


--
-- Name: user_roles Users can view own roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own roles" ON public.user_roles FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: task_submissions Users can view own submissions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own submissions" ON public.task_submissions FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: transactions Users can view own transactions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own transactions" ON public.transactions FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: email_verifications Users can view own verifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own verifications" ON public.email_verifications FOR SELECT USING ((email = ((current_setting('request.jwt.claims'::text, true))::json ->> 'email'::text)));


--
-- Name: ad_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ad_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_login_attempts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_login_attempts ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_totp_secrets; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_totp_secrets ENABLE ROW LEVEL SECURITY;

--
-- Name: ads; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ads ENABLE ROW LEVEL SECURITY;

--
-- Name: ai_config; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ai_config ENABLE ROW LEVEL SECURITY;

--
-- Name: ai_prompts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ai_prompts ENABLE ROW LEVEL SECURITY;

--
-- Name: allowed_email_domains; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.allowed_email_domains ENABLE ROW LEVEL SECURITY;

--
-- Name: announcements; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

--
-- Name: app_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: chat_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: chat_sessions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.chat_sessions ENABLE ROW LEVEL SECURITY;

--
-- Name: checkin_milestone_awards checkin_ma_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY checkin_ma_select_own ON public.checkin_milestone_awards FOR SELECT TO authenticated USING ((auth.uid() = user_id));


--
-- Name: checkin_milestone_awards checkin_ma_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY checkin_ma_select_staff ON public.checkin_milestone_awards FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: checkin_milestone_awards; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.checkin_milestone_awards ENABLE ROW LEVEL SECURITY;

--
-- Name: checkin_milestones; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.checkin_milestones ENABLE ROW LEVEL SECURITY;

--
-- Name: checkin_milestones checkin_milestones_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY checkin_milestones_read ON public.checkin_milestones FOR SELECT TO authenticated USING (true);


--
-- Name: checkin_milestones checkin_milestones_staff_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY checkin_milestones_staff_all ON public.checkin_milestones TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: daily_checkins; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.daily_checkins ENABLE ROW LEVEL SECURITY;

--
-- Name: daily_checkins daily_checkins_insert_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY daily_checkins_insert_own ON public.daily_checkins FOR INSERT TO authenticated WITH CHECK ((auth.uid() = user_id));


--
-- Name: daily_checkins daily_checkins_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY daily_checkins_select_own ON public.daily_checkins FOR SELECT TO authenticated USING ((auth.uid() = user_id));


--
-- Name: daily_checkins daily_checkins_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY daily_checkins_select_staff ON public.daily_checkins FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: email_campaigns; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_campaigns ENABLE ROW LEVEL SECURITY;

--
-- Name: email_deliveries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_deliveries ENABLE ROW LEVEL SECURITY;

--
-- Name: email_templates; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_templates ENABLE ROW LEVEL SECURITY;

--
-- Name: email_verifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_verifications ENABLE ROW LEVEL SECURITY;

--
-- Name: follow_verifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.follow_verifications ENABLE ROW LEVEL SECURITY;

--
-- Name: generated_comments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.generated_comments ENABLE ROW LEVEL SECURITY;

--
-- Name: landing_content; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.landing_content ENABLE ROW LEVEL SECURITY;

--
-- Name: leaderboard_awards lb_awards_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lb_awards_select_staff ON public.leaderboard_awards FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: leaderboard_rewards lb_rewards_select_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lb_rewards_select_all ON public.leaderboard_rewards FOR SELECT TO authenticated USING (true);


--
-- Name: leaderboard_rewards lb_rewards_staff_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lb_rewards_staff_all ON public.leaderboard_rewards TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: support_messages lc_messages_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lc_messages_insert ON public.support_messages FOR INSERT WITH CHECK ((EXISTS ( SELECT 1
   FROM public.support_tickets t
  WHERE ((t.id = support_messages.ticket_id) AND ((t.user_id = auth.uid()) OR public.lc_staff(auth.uid()))))));


--
-- Name: support_messages lc_messages_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lc_messages_read ON public.support_messages FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.support_tickets t
  WHERE ((t.id = support_messages.ticket_id) AND ((t.user_id = auth.uid()) OR public.lc_staff(auth.uid()))))));


--
-- Name: support_tickets lc_tickets_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lc_tickets_insert ON public.support_tickets FOR INSERT WITH CHECK ((user_id = auth.uid()));


--
-- Name: support_tickets lc_tickets_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lc_tickets_read ON public.support_tickets FOR SELECT USING (((user_id = auth.uid()) OR public.lc_staff(auth.uid())));


--
-- Name: support_tickets lc_tickets_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY lc_tickets_update ON public.support_tickets FOR UPDATE USING (((user_id = auth.uid()) OR public.lc_staff(auth.uid())));


--
-- Name: leaderboard_awards; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.leaderboard_awards ENABLE ROW LEVEL SECURITY;

--
-- Name: leaderboard_rewards; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.leaderboard_rewards ENABLE ROW LEVEL SECURITY;

--
-- Name: moderator_activity_logs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.moderator_activity_logs ENABLE ROW LEVEL SECURITY;

--
-- Name: moderator_permissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.moderator_permissions ENABLE ROW LEVEL SECURITY;

--
-- Name: notification_preferences notif_prefs_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY notif_prefs_select_own ON public.notification_preferences FOR SELECT TO authenticated USING ((auth.uid() = user_id));


--
-- Name: notification_preferences notif_prefs_update_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY notif_prefs_update_own ON public.notification_preferences FOR UPDATE TO authenticated USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));


--
-- Name: notification_preferences; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;

--
-- Name: notifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

--
-- Name: platform_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.platform_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: post_boosts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.post_boosts ENABLE ROW LEVEL SECURITY;

--
-- Name: post_boosts post_boosts_insert_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY post_boosts_insert_own ON public.post_boosts FOR INSERT TO authenticated WITH CHECK ((auth.uid() = creator_id));


--
-- Name: post_boosts post_boosts_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY post_boosts_select_own ON public.post_boosts FOR SELECT TO authenticated USING ((auth.uid() = creator_id));


--
-- Name: post_boosts post_boosts_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY post_boosts_select_staff ON public.post_boosts FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: raid_participations raid_part_insert_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_part_insert_own ON public.raid_participations FOR INSERT TO authenticated WITH CHECK ((auth.uid() = user_id));


--
-- Name: raid_participations raid_part_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_part_select_own ON public.raid_participations FOR SELECT TO authenticated USING ((auth.uid() = user_id));


--
-- Name: raid_participations raid_part_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_part_select_staff ON public.raid_participations FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: raid_participations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raid_participations ENABLE ROW LEVEL SECURITY;

--
-- Name: raid_posts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raid_posts ENABLE ROW LEVEL SECURITY;

--
-- Name: raid_posts raid_posts_insert_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_posts_insert_own ON public.raid_posts FOR INSERT TO authenticated WITH CHECK ((auth.uid() = user_id));


--
-- Name: raid_posts raid_posts_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_posts_select_own ON public.raid_posts FOR SELECT TO authenticated USING ((auth.uid() = user_id));


--
-- Name: raid_posts raid_posts_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_posts_select_staff ON public.raid_posts FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: raid_sessions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raid_sessions ENABLE ROW LEVEL SECURITY;

--
-- Name: raid_sessions raid_sessions_select_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_sessions_select_all ON public.raid_sessions FOR SELECT TO authenticated USING (true);


--
-- Name: raid_sessions raid_sessions_staff_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY raid_sessions_staff_all ON public.raid_sessions TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: referral_commissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.referral_commissions ENABLE ROW LEVEL SECURITY;

--
-- Name: referrals; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;

--
-- Name: analytics_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.analytics_events ENABLE ROW LEVEL SECURITY;


--
-- Name: ad_stats_cache; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ad_stats_cache ENABLE ROW LEVEL SECURITY;


--
-- Name: raid_verifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raid_verifications ENABLE ROW LEVEL SECURITY;


--
-- Name: task_verification_snapshots; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.task_verification_snapshots ENABLE ROW LEVEL SECURITY;

--
-- Name: sliding_banners; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.sliding_banners ENABLE ROW LEVEL SECURITY;

--
-- Name: sliding_banners sliding_banners_select_staff; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY sliding_banners_select_staff ON public.sliding_banners FOR SELECT TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: sliding_banners sliding_banners_select_users; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY sliding_banners_select_users ON public.sliding_banners FOR SELECT TO authenticated USING ((is_active = true));


--
-- Name: sliding_banners sliding_banners_staff_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY sliding_banners_staff_all ON public.sliding_banners TO authenticated USING ((public.has_role(auth.uid(), 'admin'::public.app_role) OR public.has_role(auth.uid(), 'moderator'::public.app_role)));


--
-- Name: smtp_config; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.smtp_config ENABLE ROW LEVEL SECURITY;

--
-- Name: support_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: support_tickets; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;

--
-- Name: task_submissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.task_submissions ENABLE ROW LEVEL SECURITY;

--
-- Name: transactions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

--
-- Name: user_roles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO postgres;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text) TO anon;
GRANT ALL ON FUNCTION public.credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text) TO authenticated;
GRANT ALL ON FUNCTION public.credit_purchase_points(_user_id uuid, _points integer, _amount_paid numeric, _reference text) TO service_role;


--
-- Name: FUNCTION end_support_chat(p_ticket_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid) TO anon;
GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid) TO service_role;


--
-- Name: FUNCTION end_support_chat(p_ticket_id uuid, p_resolved boolean); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid, p_resolved boolean) TO anon;
GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid, p_resolved boolean) TO authenticated;
GRANT ALL ON FUNCTION public.end_support_chat(p_ticket_id uuid, p_resolved boolean) TO service_role;


--
-- Name: FUNCTION ensure_support_ticket(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.ensure_support_ticket() TO anon;
GRANT ALL ON FUNCTION public.ensure_support_ticket() TO authenticated;
GRANT ALL ON FUNCTION public.ensure_support_ticket() TO service_role;


--
-- Name: FUNCTION get_public_branding(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.get_public_branding() TO anon;
GRANT ALL ON FUNCTION public.get_public_branding() TO authenticated;
GRANT ALL ON FUNCTION public.get_public_branding() TO service_role;


--
-- Name: FUNCTION get_support_ticket(p_ticket_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.get_support_ticket(p_ticket_id uuid) TO anon;
GRANT ALL ON FUNCTION public.get_support_ticket(p_ticket_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_support_ticket(p_ticket_id uuid) TO service_role;


--
-- Name: FUNCTION handle_new_user(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.handle_new_user() TO anon;
GRANT ALL ON FUNCTION public.handle_new_user() TO authenticated;
GRANT ALL ON FUNCTION public.handle_new_user() TO service_role;


--
-- Name: FUNCTION has_role(_user_id uuid, _role public.app_role); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO anon;
GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO authenticated;
GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO service_role;


--
-- Name: FUNCTION get_raid_state(_user_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.get_raid_state(_user_id uuid) TO anon;
GRANT ALL ON FUNCTION public.get_raid_state(_user_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_raid_state(_user_id uuid) TO service_role;


--
-- Name: FUNCTION join_raid(_user_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.join_raid(_user_id uuid) TO anon;
GRANT ALL ON FUNCTION public.join_raid(_user_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.join_raid(_user_id uuid) TO service_role;


--
-- Name: FUNCTION submit_raid_post(_user_id uuid, p_post_url text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.submit_raid_post(_user_id uuid, p_post_url text) TO anon;
GRANT ALL ON FUNCTION public.submit_raid_post(_user_id uuid, p_post_url text) TO authenticated;
GRANT ALL ON FUNCTION public.submit_raid_post(_user_id uuid, p_post_url text) TO service_role;


--
-- Name: FUNCTION lc_staff(uid uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.lc_staff(uid uuid) TO anon;
GRANT ALL ON FUNCTION public.lc_staff(uid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.lc_staff(uid uuid) TO service_role;


--
-- Name: FUNCTION lc_touch_updated_at(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.lc_touch_updated_at() TO anon;
GRANT ALL ON FUNCTION public.lc_touch_updated_at() TO authenticated;
GRANT ALL ON FUNCTION public.lc_touch_updated_at() TO service_role;


--
-- Name: FUNCTION list_support_tickets(p_status text, p_search text, p_limit integer, p_offset integer); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.list_support_tickets(p_status text, p_search text, p_limit integer, p_offset integer) TO anon;
GRANT ALL ON FUNCTION public.list_support_tickets(p_status text, p_search text, p_limit integer, p_offset integer) TO authenticated;
GRANT ALL ON FUNCTION public.list_support_tickets(p_status text, p_search text, p_limit integer, p_offset integer) TO service_role;


--
-- Name: FUNCTION mark_support_ticket_read(p_ticket_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.mark_support_ticket_read(p_ticket_id uuid) TO anon;
GRANT ALL ON FUNCTION public.mark_support_ticket_read(p_ticket_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mark_support_ticket_read(p_ticket_id uuid) TO service_role;


--
-- Name: FUNCTION my_chat_summary(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.my_chat_summary() TO anon;
GRANT ALL ON FUNCTION public.my_chat_summary() TO authenticated;
GRANT ALL ON FUNCTION public.my_chat_summary() TO service_role;


--
-- Name: FUNCTION open_support_chat(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.open_support_chat() TO anon;
GRANT ALL ON FUNCTION public.open_support_chat() TO authenticated;
GRANT ALL ON FUNCTION public.open_support_chat() TO service_role;


--
-- Name: FUNCTION open_support_ticket(p_ticket_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.open_support_ticket(p_ticket_id uuid) TO anon;
GRANT ALL ON FUNCTION public.open_support_ticket(p_ticket_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.open_support_ticket(p_ticket_id uuid) TO service_role;


--
-- Name: FUNCTION record_email_open(delivery_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.record_email_open(delivery_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.record_email_open(delivery_id uuid) TO anon;
GRANT ALL ON FUNCTION public.record_email_open(delivery_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.record_email_open(delivery_id uuid) TO service_role;


--
-- Name: FUNCTION reply_support_ticket(p_ticket_id uuid, p_message text, p_is_staff boolean); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_message text, p_is_staff boolean) TO anon;
GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_message text, p_is_staff boolean) TO authenticated;
GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_message text, p_is_staff boolean) TO service_role;


--
-- Name: FUNCTION reply_support_ticket(p_ticket_id uuid, p_body text, p_attachment jsonb); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_body text, p_attachment jsonb) TO anon;
GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_body text, p_attachment jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.reply_support_ticket(p_ticket_id uuid, p_body text, p_attachment jsonb) TO service_role;


--
-- Name: FUNCTION rls_auto_enable(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.rls_auto_enable() TO anon;
GRANT ALL ON FUNCTION public.rls_auto_enable() TO authenticated;
GRANT ALL ON FUNCTION public.rls_auto_enable() TO service_role;


--
-- Name: FUNCTION set_support_ticket_status(p_ticket_id uuid, p_status text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.set_support_ticket_status(p_ticket_id uuid, p_status text) TO anon;
GRANT ALL ON FUNCTION public.set_support_ticket_status(p_ticket_id uuid, p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.set_support_ticket_status(p_ticket_id uuid, p_status text) TO service_role;


--
-- Name: FUNCTION update_app_settings_timestamp(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.update_app_settings_timestamp() TO anon;
GRANT ALL ON FUNCTION public.update_app_settings_timestamp() TO authenticated;
GRANT ALL ON FUNCTION public.update_app_settings_timestamp() TO service_role;


--
-- Name: FUNCTION update_landing_content_timestamp(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.update_landing_content_timestamp() TO anon;
GRANT ALL ON FUNCTION public.update_landing_content_timestamp() TO authenticated;
GRANT ALL ON FUNCTION public.update_landing_content_timestamp() TO service_role;


--
-- Name: FUNCTION update_updated_at_column(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.update_updated_at_column() TO anon;
GRANT ALL ON FUNCTION public.update_updated_at_column() TO authenticated;
GRANT ALL ON FUNCTION public.update_updated_at_column() TO service_role;


--
-- Name: TABLE ad_settings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ad_settings TO anon;
GRANT ALL ON TABLE public.ad_settings TO authenticated;
GRANT ALL ON TABLE public.ad_settings TO service_role;


--
-- Name: TABLE admin_login_attempts; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.admin_login_attempts TO anon;
GRANT ALL ON TABLE public.admin_login_attempts TO authenticated;
GRANT ALL ON TABLE public.admin_login_attempts TO service_role;


--
-- Name: TABLE admin_totp_secrets; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.admin_totp_secrets TO anon;
GRANT ALL ON TABLE public.admin_totp_secrets TO authenticated;
GRANT ALL ON TABLE public.admin_totp_secrets TO service_role;


--
-- Name: TABLE ads; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ads TO anon;
GRANT ALL ON TABLE public.ads TO authenticated;
GRANT ALL ON TABLE public.ads TO service_role;


--
-- Name: TABLE ai_config; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ai_config TO anon;
GRANT ALL ON TABLE public.ai_config TO authenticated;
GRANT ALL ON TABLE public.ai_config TO service_role;


--
-- Name: TABLE ai_prompts; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ai_prompts TO anon;
GRANT ALL ON TABLE public.ai_prompts TO authenticated;
GRANT ALL ON TABLE public.ai_prompts TO service_role;


--
-- Name: TABLE allowed_email_domains; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.allowed_email_domains TO anon;
GRANT ALL ON TABLE public.allowed_email_domains TO authenticated;
GRANT ALL ON TABLE public.allowed_email_domains TO service_role;


--
-- Name: TABLE analytics_events; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.analytics_events TO anon;
GRANT ALL ON TABLE public.analytics_events TO authenticated;
GRANT ALL ON TABLE public.analytics_events TO service_role;


--
-- Name: TABLE ad_stats_cache; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ad_stats_cache TO anon;
GRANT ALL ON TABLE public.ad_stats_cache TO authenticated;
GRANT ALL ON TABLE public.ad_stats_cache TO service_role;


--
-- Name: TABLE announcements; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.announcements TO anon;
GRANT ALL ON TABLE public.announcements TO authenticated;
GRANT ALL ON TABLE public.announcements TO service_role;


--
-- Name: TABLE app_settings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.app_settings TO anon;
GRANT ALL ON TABLE public.app_settings TO authenticated;
GRANT ALL ON TABLE public.app_settings TO service_role;


--
-- Name: TABLE chat_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.chat_messages TO anon;
GRANT ALL ON TABLE public.chat_messages TO authenticated;
GRANT ALL ON TABLE public.chat_messages TO service_role;


--
-- Name: TABLE chat_sessions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.chat_sessions TO anon;
GRANT ALL ON TABLE public.chat_sessions TO authenticated;
GRANT ALL ON TABLE public.chat_sessions TO service_role;


--
-- Name: TABLE checkin_milestone_awards; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.checkin_milestone_awards TO anon;
GRANT ALL ON TABLE public.checkin_milestone_awards TO authenticated;
GRANT ALL ON TABLE public.checkin_milestone_awards TO service_role;


--
-- Name: TABLE checkin_milestones; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.checkin_milestones TO anon;
GRANT ALL ON TABLE public.checkin_milestones TO authenticated;
GRANT ALL ON TABLE public.checkin_milestones TO service_role;


--
-- Name: TABLE daily_checkins; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.daily_checkins TO anon;
GRANT ALL ON TABLE public.daily_checkins TO authenticated;
GRANT ALL ON TABLE public.daily_checkins TO service_role;


--
-- Name: TABLE email_campaigns; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_campaigns TO anon;
GRANT ALL ON TABLE public.email_campaigns TO authenticated;
GRANT ALL ON TABLE public.email_campaigns TO service_role;


--
-- Name: TABLE email_deliveries; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_deliveries TO anon;
GRANT ALL ON TABLE public.email_deliveries TO authenticated;
GRANT ALL ON TABLE public.email_deliveries TO service_role;


--
-- Name: TABLE email_templates; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_templates TO anon;
GRANT ALL ON TABLE public.email_templates TO authenticated;
GRANT ALL ON TABLE public.email_templates TO service_role;


--
-- Name: TABLE email_verifications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_verifications TO anon;
GRANT ALL ON TABLE public.email_verifications TO authenticated;
GRANT ALL ON TABLE public.email_verifications TO service_role;


--
-- Name: TABLE follow_verifications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.follow_verifications TO anon;
GRANT ALL ON TABLE public.follow_verifications TO authenticated;
GRANT ALL ON TABLE public.follow_verifications TO service_role;


--
-- Name: TABLE generated_comments; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.generated_comments TO anon;
GRANT ALL ON TABLE public.generated_comments TO authenticated;
GRANT ALL ON TABLE public.generated_comments TO service_role;


--
-- Name: TABLE landing_content; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.landing_content TO anon;
GRANT ALL ON TABLE public.landing_content TO authenticated;
GRANT ALL ON TABLE public.landing_content TO service_role;


--
-- Name: TABLE leaderboard_awards; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.leaderboard_awards TO anon;
GRANT ALL ON TABLE public.leaderboard_awards TO authenticated;
GRANT ALL ON TABLE public.leaderboard_awards TO service_role;


--
-- Name: TABLE leaderboard_rewards; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.leaderboard_rewards TO anon;
GRANT ALL ON TABLE public.leaderboard_rewards TO authenticated;
GRANT ALL ON TABLE public.leaderboard_rewards TO service_role;


--
-- Name: TABLE moderator_activity_logs; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.moderator_activity_logs TO anon;
GRANT ALL ON TABLE public.moderator_activity_logs TO authenticated;
GRANT ALL ON TABLE public.moderator_activity_logs TO service_role;


--
-- Name: TABLE moderator_permissions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.moderator_permissions TO anon;
GRANT ALL ON TABLE public.moderator_permissions TO authenticated;
GRANT ALL ON TABLE public.moderator_permissions TO service_role;


--
-- Name: TABLE notification_preferences; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.notification_preferences TO anon;
GRANT ALL ON TABLE public.notification_preferences TO authenticated;
GRANT ALL ON TABLE public.notification_preferences TO service_role;


--
-- Name: TABLE notifications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.notifications TO anon;
GRANT ALL ON TABLE public.notifications TO authenticated;
GRANT ALL ON TABLE public.notifications TO service_role;


--
-- Name: TABLE platform_settings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.platform_settings TO anon;
GRANT ALL ON TABLE public.platform_settings TO authenticated;
GRANT ALL ON TABLE public.platform_settings TO service_role;


--
-- Name: TABLE post_boosts; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.post_boosts TO anon;
GRANT ALL ON TABLE public.post_boosts TO authenticated;
GRANT ALL ON TABLE public.post_boosts TO service_role;


--
-- Name: TABLE profiles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profiles TO anon;
GRANT ALL ON TABLE public.profiles TO authenticated;
GRANT ALL ON TABLE public.profiles TO service_role;


--
-- Name: TABLE raid_participations; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.raid_participations TO anon;
GRANT ALL ON TABLE public.raid_participations TO authenticated;
GRANT ALL ON TABLE public.raid_participations TO service_role;


--
-- Name: TABLE raid_posts; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.raid_posts TO anon;
GRANT ALL ON TABLE public.raid_posts TO authenticated;
GRANT ALL ON TABLE public.raid_posts TO service_role;


--
-- Name: TABLE raid_sessions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.raid_sessions TO anon;
GRANT ALL ON TABLE public.raid_sessions TO authenticated;
GRANT ALL ON TABLE public.raid_sessions TO service_role;


--
-- Name: TABLE referral_commissions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.referral_commissions TO anon;
GRANT ALL ON TABLE public.referral_commissions TO authenticated;
GRANT ALL ON TABLE public.referral_commissions TO service_role;


--
-- Name: TABLE referrals; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.referrals TO anon;
GRANT ALL ON TABLE public.referrals TO authenticated;
GRANT ALL ON TABLE public.referrals TO service_role;


--
-- Name: TABLE raid_verifications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.raid_verifications TO anon;
GRANT ALL ON TABLE public.raid_verifications TO authenticated;
GRANT ALL ON TABLE public.raid_verifications TO service_role;


--
-- Name: TABLE sliding_banners; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.sliding_banners TO anon;
GRANT ALL ON TABLE public.sliding_banners TO authenticated;
GRANT ALL ON TABLE public.sliding_banners TO service_role;


--
-- Name: TABLE smtp_config; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.smtp_config TO anon;
GRANT ALL ON TABLE public.smtp_config TO authenticated;
GRANT ALL ON TABLE public.smtp_config TO service_role;


--
-- Name: TABLE support_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.support_messages TO anon;
GRANT ALL ON TABLE public.support_messages TO authenticated;
GRANT ALL ON TABLE public.support_messages TO service_role;


--
-- Name: TABLE support_tickets; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.support_tickets TO anon;
GRANT ALL ON TABLE public.support_tickets TO authenticated;
GRANT ALL ON TABLE public.support_tickets TO service_role;


--
-- Name: TABLE task_verification_snapshots; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.task_verification_snapshots TO anon;
GRANT ALL ON TABLE public.task_verification_snapshots TO authenticated;
GRANT ALL ON TABLE public.task_verification_snapshots TO service_role;


--
-- Name: TABLE task_submissions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.task_submissions TO anon;
GRANT ALL ON TABLE public.task_submissions TO authenticated;
GRANT ALL ON TABLE public.task_submissions TO service_role;


--
-- Name: TABLE transactions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.transactions TO anon;
GRANT ALL ON TABLE public.transactions TO authenticated;
GRANT ALL ON TABLE public.transactions TO service_role;


--
-- Name: TABLE user_roles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.user_roles TO anon;
GRANT ALL ON TABLE public.user_roles TO authenticated;
GRANT ALL ON TABLE public.user_roles TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- PostgreSQL database dump complete
--

\unrestrict 70hjauQzeZO1HlAkYN79N8AatYJq32a91K2Bet53lLCCfHzj2MMxJd0XvGo8cCm

