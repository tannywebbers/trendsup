-- Allow admins/moderators to update any profile (manual credit/debit, etc.)
-- Without this, AdminUserDetail credit/debit and AdminPanel task approval run
-- through the client (auth.uid() = admin), but the profiles UPDATE RLS policy
-- "Users can update own profile" (qual auth.uid() = user_id) matches zero rows
-- when crediting someone else. PostgREST returns success with 0 rows affected,
-- so transaction/notification are written while tik_points never changes.
create policy "Admins and moderators can update profiles"
  on public.profiles for update
  to authenticated
  using (
    public.has_role(auth.uid(), 'admin'::public.app_role)
    or public.has_role(auth.uid(), 'moderator'::public.app_role)
  )
  with check (
    public.has_role(auth.uid(), 'admin'::public.app_role)
    or public.has_role(auth.uid(), 'moderator'::public.app_role)
  );
