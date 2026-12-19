-- Reusable SQL Update File
-- Use this file for future SQL updates and run it in the Supabase SQL Editor.
-- Keep statements idempotent (CREATE OR REPLACE, IF NOT EXISTS, DROP ... IF EXISTS).

-- Ensure admin_registered_users allows hr, admin, and super_admin (case-insensitive)
drop function if exists public.admin_registered_users();
create or replace function public.admin_registered_users()
returns table (
  user_profile_id uuid,
  auth_user_id uuid,
  username text,
  email text,
  app_role text,
  is_active boolean,
  is_banned boolean,
  employee_id uuid,
  employee_no text,
  full_name text,
  photo_url text,
  employment_status text,
  leave_credit_days numeric,
  leave_used_days numeric,
  leave_remaining_days numeric,
  offset_balance_hours numeric,
  registered_at timestamptz,
  email_confirmed_at timestamptz,
  last_sign_in_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile public.user_profiles;
  r record;
begin
  select *
  into v_profile
  from public.user_profiles up
  where up.auth_user_id = auth.uid()
    and lower(trim(coalesce(up.app_role, ''))) in ('hr', 'admin', 'super_admin')
    and up.is_active = true
  limit 1;

  if v_profile.id is null then
    raise exception 'Admin access is required.';
  end if;

  for r in
    select up_item.employee_id
    from public.user_profiles up_item
    where up_item.employee_id is not null
  loop
    perform public.sync_employee_leave_credits(r.employee_id, current_date);
  end loop;

  return query
  select
    up.id as user_profile_id,
    au.id as auth_user_id,
    up.username,
    au.email::text as email,
    up.app_role,
    up.is_active,
    coalesce(au.banned_until > now(), false) as is_banned,
    e.id as employee_id,
    e.employee_no,
    nullif(trim(concat_ws(' ', e.first_name, e.middle_name, e.last_name, e.suffix)), '') as full_name,
    e.photo_url,
    e.employment_status,
    coalesce(lb.annual_credit_days, case when e.id is null then null else 0 end) as leave_credit_days,
    coalesce(lb.used_days, case when e.id is null then null else 0 end) as leave_used_days,
    case
      when e.id is null then null
      else public.get_available_leave_days(e.id, current_date)
    end as leave_remaining_days,
    coalesce(ob.balance_hours, case when e.id is null then null else 0 end) as offset_balance_hours,
    up.created_at as registered_at,
    au.email_confirmed_at,
    au.last_sign_in_at
  from public.user_profiles up
  join auth.users au on au.id = up.auth_user_id
  left join public.employees e on e.id = up.employee_id
  left join public.leave_balances lb on lb.employee_id = e.id
  left join public.offset_balances ob on ob.employee_id = e.id
  where (
    lower(trim(v_profile.app_role)) not in ('hr', 'admin')
    or not exists (
      select 1
      from public.hr_company_assignments hca
      where hca.user_profile_id = v_profile.id
    )
    or exists (
      select 1
      from public.employee_assignments ea_check
      left join public.stores s_check on s_check.id = ea_check.store_id
      where ea_check.employee_id = e.id
        and (
          ea_check.company_id in (
            select hca.company_id
            from public.hr_company_assignments hca
            where hca.user_profile_id = v_profile.id
          )
          or s_check.company_id in (
            select hca.company_id
            from public.hr_company_assignments hca
            where hca.user_profile_id = v_profile.id
          )
        )
    )
  )
  order by up.created_at desc;
end;
$$;

grant execute on function public.admin_registered_users() to authenticated;
notify pgrst, 'reload schema';

-- ============================================================================
-- Global Perks Service Suspension & Reopen Date Windows
-- ============================================================================
create table if not exists public.perk_service_settings (
  id boolean primary key default true check (id = true),
  is_suspended boolean not null default true,
  reopen_windows jsonb not null default '[]'::jsonb,
  updated_by text,
  updated_at timestamptz not null default now()
);

alter table public.perk_service_settings enable row level security;

grant select on public.perk_service_settings to authenticated, anon, service_role;
grant all on public.perk_service_settings to service_role;

drop policy if exists "Read perk service settings" on public.perk_service_settings;
create policy "Read perk service settings"
  on public.perk_service_settings for select
  to authenticated, anon
  using (true);

insert into public.perk_service_settings (
  id,
  is_suspended,
  reopen_windows,
  updated_by,
  updated_at
)
values (
  true,
  true,
  '[{"start":"2026-12-23","end":"2026-12-25"},{"start":"2026-12-30","end":"2027-01-01"}]'::jsonb,
  'system_seed',
  now()
)
on conflict (id) do nothing;

drop function if exists public.get_perk_service_settings();
create or replace function public.get_perk_service_settings()
returns table (
  is_suspended boolean,
  reopen_windows jsonb,
  updated_by text,
  updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return query
  select
    coalesce(s.is_suspended, false) as is_suspended,
    coalesce(s.reopen_windows, '[]'::jsonb) as reopen_windows,
    s.updated_by,
    s.updated_at
  from public.perk_service_settings s
  where s.id = true
  limit 1;

  if not found then
    return query select false, '[]'::jsonb, null::text, now();
  end if;
end;
$$;

drop function if exists public.admin_update_perk_service_settings(boolean, jsonb, text);
create or replace function public.admin_update_perk_service_settings(
  p_is_suspended boolean,
  p_reopen_windows jsonb default '[]'::jsonb,
  p_performed_by text default null
)
returns table (
  is_suspended boolean,
  reopen_windows jsonb,
  updated_by text,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_username text;
  v_actor text;
  v_windows jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  select lower(trim(coalesce(up.app_role, ''))), up.username
  into v_role, v_username
  from public.user_profiles up
  where up.auth_user_id = v_uid
    and up.is_active = true
  limit 1;

  if v_role not in ('super_admin', 'hr') then
    raise exception 'Super Admin or HR access is required.';
  end if;

  v_actor := coalesce(nullif(trim(p_performed_by), ''), nullif(trim(v_username), ''), 'HR Admin');
  v_windows := case
    when p_reopen_windows is not null and jsonb_typeof(p_reopen_windows) = 'array'
      then p_reopen_windows
    else '[]'::jsonb
  end;

  insert into public.perk_service_settings (
    id,
    is_suspended,
    reopen_windows,
    updated_by,
    updated_at
  )
  values (
    true,
    coalesce(p_is_suspended, false),
    v_windows,
    v_actor,
    now()
  )
  on conflict (id) do update
  set is_suspended = excluded.is_suspended,
      reopen_windows = excluded.reopen_windows,
      updated_by = excluded.updated_by,
      updated_at = now();

  return query
  select
    s.is_suspended,
    s.reopen_windows,
    s.updated_by,
    s.updated_at
  from public.perk_service_settings s
  where s.id = true;
end;
$$;

grant execute on function public.get_perk_service_settings() to authenticated, anon, service_role;
grant execute on function public.admin_update_perk_service_settings(boolean, jsonb, text) to authenticated, service_role;

notify pgrst, 'reload schema';
