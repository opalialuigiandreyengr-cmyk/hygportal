-- Migration 0247: Company scoping for Point Accounts & Point Transactions (Points Management & Reports Screen)
-- Ensures HR users (e.g. seven11_hr / DU99, chits_hr / CHITS, hyg_hr / Goldilocks)
-- only view and export points accounts and point transactions for employees in their
-- assigned companies in hr_company_assignments, while Super Admin sees all.

create or replace function public.can_view_employee_company(
  p_employee_id uuid,
  p_auth_user_id uuid,
  p_user_profile_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_profile_id uuid;
  v_role text;
  v_caller_emp_id uuid;
  v_hr_company_ids uuid[];
  v_target_emp_id uuid := p_employee_id;
  v_emp_company_ids uuid[];
begin
  if v_uid is null then
    return false;
  end if;

  select up.id, lower(trim(coalesce(up.app_role, ''))), up.employee_id
  into v_profile_id, v_role, v_caller_emp_id
  from public.user_profiles up
  where up.auth_user_id = v_uid
    and up.is_active = true
  limit 1;

  if v_role = 'super_admin' then
    return true;
  end if;

  if v_role in ('hr', 'admin') and v_profile_id is not null then
    select array_agg(hca.company_id)
    into v_hr_company_ids
    from public.hr_company_assignments hca
    where hca.user_profile_id = v_profile_id;

    -- Unrestricted HR/admin if no company assignments exist
    if v_hr_company_ids is null or cardinality(v_hr_company_ids) = 0 then
      return true;
    end if;

    if v_target_emp_id is null then
      select up2.employee_id
      into v_target_emp_id
      from public.user_profiles up2
      where (p_user_profile_id is not null and up2.id = p_user_profile_id)
         or (p_auth_user_id is not null and up2.auth_user_id = p_auth_user_id)
      limit 1;
    end if;

    if v_target_emp_id is null then
      return false;
    end if;

    select array_agg(distinct cid)
    into v_emp_company_ids
    from (
      select coalesce(ea.company_id, s.company_id) as cid
      from public.employee_assignments ea
      left join public.stores s on s.id = ea.store_id
      where ea.employee_id = v_target_emp_id
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
    ) sub
    where cid is not null;

    if v_emp_company_ids is null or cardinality(v_emp_company_ids) = 0 then
      select array_agg(distinct cid)
      into v_emp_company_ids
      from (
        select coalesce(ea.company_id, s.company_id) as cid
        from public.employee_assignments ea
        left join public.stores s on s.id = ea.store_id
        where ea.employee_id = v_target_emp_id
      ) sub
      where cid is not null;
    end if;

    if v_emp_company_ids is not null and cardinality(v_emp_company_ids) > 0 then
      return v_emp_company_ids && v_hr_company_ids;
    end if;

    return false;
  end if;

  return (p_auth_user_id is not null and p_auth_user_id = v_uid)
      or (v_profile_id is not null and p_user_profile_id is not null and p_user_profile_id = v_profile_id)
      or (v_caller_emp_id is not null and p_employee_id is not null and p_employee_id = v_caller_emp_id);
end;
$$;

grant execute on function public.can_view_employee_company(uuid, uuid, uuid) to authenticated, anon, service_role;

-- 1. Scope admin_get_point_accounts()
drop function if exists public.admin_get_point_accounts();
create or replace function public.admin_get_point_accounts()
returns table (
  id uuid,
  user_profile_id uuid,
  auth_user_id uuid,
  employee_id uuid,
  balance numeric,
  created_at timestamptz,
  updated_at timestamptz,
  employee_name text,
  employee_email text,
  department_name text,
  position_name text,
  company_name text
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select
    a.id,
    a.user_profile_id,
    a.auth_user_id,
    a.employee_id,
    a.balance,
    a.created_at,
    a.updated_at,
    coalesce(
      trim(concat_ws(' ', e.first_name, e.last_name)),
      p.display_name,
      'Employee'
    )::text as employee_name,
    coalesce(e.email, to_jsonb(p)->>'email', '')::text as employee_email,
    coalesce(d.name, to_jsonb(e)->>'department', 'General')::text as department_name,
    coalesce(to_jsonb(pos)->>'name', to_jsonb(pos)->>'title', 'STAFF')::text as position_name,
    coalesce(c.name, 'HYG Corporate')::text as company_name
  from public.user_hyg_point_accounts a
  left join public.user_profiles p on p.id = a.user_profile_id
  left join public.employees e on e.id = a.employee_id
  left join public.departments d on d.id = e.department_id
  left join public.positions pos on pos.id = e.position_id
  left join public.companies c on c.id = e.company_id
  where public.can_view_employee_company(a.employee_id, a.auth_user_id, a.user_profile_id)
  order by a.balance desc, a.updated_at desc;
end;
$$;

-- 2. Scope admin_get_point_transactions()
drop function if exists public.admin_get_point_transactions();
create or replace function public.admin_get_point_transactions()
returns table (
  id text,
  employee text,
  type text,
  points text,
  status text,
  reason text,
  date text,
  performedBy text
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select
    t.id::text,
    coalesce(
      trim(concat_ws(' ', e.first_name, e.last_name)),
      p.display_name,
      'Employee'
    )::text as employee,
    case when t.points >= 0 then 'Awarded' else 'Deducted' end::text as type,
    concat(case when t.points >= 0 then '+' else '-' end, t.points::int, ' Pts')::text as points,
    coalesce(t.status, 'released')::text as status,
    coalesce(t.note, t.source, '-')::text as reason,
    to_char(t.created_at, 'YYYY-MM-DD HH24:MI')::text as date,
    'HR Admin'::text as performedBy
  from public.user_hyg_point_transactions t
  left join public.user_profiles p on p.id = t.user_profile_id
  left join public.employees e on e.id = t.employee_id
  where public.can_view_employee_company(t.employee_id, t.auth_user_id, t.user_profile_id)
  order by t.created_at desc
  limit 100;
end;
$$;

grant execute on function public.admin_get_point_accounts() to anon, authenticated, service_role;
grant execute on function public.admin_get_point_transactions() to anon, authenticated, service_role;

-- 3. Scope direct table SELECT RLS on user_hyg_point_accounts and user_hyg_point_transactions
alter table public.user_hyg_point_accounts enable row level security;
drop policy if exists "Company scoped select user_hyg_point_accounts" on public.user_hyg_point_accounts;
drop policy if exists "Allow read access to user_hyg_point_accounts" on public.user_hyg_point_accounts;
create policy "Company scoped select user_hyg_point_accounts"
  on public.user_hyg_point_accounts for select
  to authenticated
  using (public.can_view_employee_company(employee_id, auth_user_id, user_profile_id));

alter table public.user_hyg_point_transactions enable row level security;
drop policy if exists "Company scoped select user_hyg_point_transactions" on public.user_hyg_point_transactions;
drop policy if exists "Allow read access to user_hyg_point_transactions" on public.user_hyg_point_transactions;
create policy "Company scoped select user_hyg_point_transactions"
  on public.user_hyg_point_transactions for select
  to authenticated
  using (public.can_view_employee_company(employee_id, auth_user_id, user_profile_id));

notify pgrst, 'reload schema';
