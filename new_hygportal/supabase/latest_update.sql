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
