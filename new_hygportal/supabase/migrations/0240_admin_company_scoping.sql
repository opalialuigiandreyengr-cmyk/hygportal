-- Migration 0240: Extend company-level scoping (hr_company_assignments) to the admin role
-- When an admin (or hr) user has assigned companies in public.hr_company_assignments,
-- all directories and request/user feeds powering the Dashboard, All Requests, Employees,
-- and Users screens filter to only those assigned companies.

-- 1. hr_company_directory
drop function if exists public.hr_company_directory(text, text);

create or replace function public.hr_company_directory(
  p_username text default null,
  p_password text default null
)
returns table (
  company_id uuid,
  company_name text,
  company_code text,
  contact_number text,
  address text,
  logo_url text,
  is_active boolean
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_role text;
  v_user_profile_id uuid;
begin
  select up.app_role, up.id
  into v_user_role, v_user_profile_id
  from public.user_profiles up
  where up.auth_user_id = auth.uid()
    and up.is_active = true;

  if not (
    public.is_hr_staff()
    or (
      lower(trim(coalesce(p_username, ''))) = 'hyg_hr'
      and coalesce(p_password, '') = 'hyg_hr2026'
    )
  ) then
    raise exception 'HR access is required.';
  end if;

  return query
  select
    c.id as company_id,
    c.name as company_name,
    c.code as company_code,
    coalesce(nullif(c.contact_number, ''), '-') as contact_number,
    coalesce(nullif(c.address, ''), '-') as address,
    c.logo_url,
    c.is_active
  from public.companies c
  where c.is_active = true
    and (
      v_user_role is null
      or lower(trim(v_user_role)) not in ('hr', 'admin')
      or not exists (
        select 1
        from public.hr_company_assignments hca
        where hca.user_profile_id = v_user_profile_id
      )
      or c.id in (
        select hca.company_id
        from public.hr_company_assignments hca
        where hca.user_profile_id = v_user_profile_id
      )
    )
  order by c.name;
end;
$$;

grant execute on function public.hr_company_directory(text, text) to anon, authenticated;

-- 2. hr_employee_directory
drop function if exists public.hr_employee_directory(text, text);

create or replace function public.hr_employee_directory(
  p_username text default null,
  p_password text default null
)
returns table (
  employee_id uuid,
  employee_no text,
  full_name text,
  first_name text,
  middle_name text,
  last_name text,
  suffix text,
  email text,
  phone text,
  photo_url text,
  employment_status text,
  birth_date date,
  company_name text,
  department_name text,
  position_name text,
  hired_date date,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_role text;
  v_user_profile_id uuid;
begin
  select app_role, id
  into v_user_role, v_user_profile_id
  from public.user_profiles
  where auth_user_id = auth.uid()
    and is_active = true;

  if not (
    public.is_hr_staff()
    or (
      lower(trim(coalesce(p_username, ''))) = 'hyg_hr'
      and coalesce(p_password, '') = 'hyg_hr2026'
    )
  ) then
    raise exception 'HR access is required.';
  end if;

  return query
  select
    e.id as employee_id,
    e.employee_no,
    trim(concat_ws(
      ' ',
      case
        when lower(trim(coalesce(e.first_name, ''))) in ('', 'n/a', 'na') then null
        else trim(e.first_name)
      end,
      case
        when lower(trim(coalesce(e.middle_name, ''))) in ('', 'n/a', 'na') then null
        else upper(left(trim(e.middle_name), 1)) || '.'
      end,
      case
        when lower(trim(coalesce(e.last_name, ''))) in ('', 'n/a', 'na') then null
        else trim(e.last_name)
      end,
      case
        when lower(trim(coalesce(e.suffix, ''))) in ('', 'n/a', 'na') then null
        else trim(e.suffix)
      end
    )) as full_name,
    e.first_name,
    e.middle_name,
    e.last_name,
    e.suffix,
    e.email,
    e.phone,
    e.photo_url,
    coalesce(nullif(trim(e.employment_status), ''), 'pending') as employment_status,
    e.birth_date,
    c.name as company_name,
    d.name as department_name,
    p.name as position_name,
    ea.effective_from as hired_date,
    e.created_at
  from public.employees e
  left join public.employee_profile_details epd on epd.employee_id = e.id
  left join lateral (
    select *
    from public.employee_assignments current_ea
    where current_ea.employee_id = e.id
      and current_ea.is_primary = true
    order by
      case
        when current_ea.effective_to is null or current_ea.effective_to >= current_date then 0
        else 1
      end,
      current_ea.effective_from desc,
      current_ea.created_at desc
    limit 1
  ) ea on true
  left join public.companies c on c.id = ea.company_id
  left join public.departments d on d.id = ea.department_id
  left join public.positions p on p.id = ea.position_id
  where (
    v_user_role is null
    or lower(trim(v_user_role)) not in ('hr', 'admin')
    or not exists (
      select 1
      from public.hr_company_assignments
      where user_profile_id = v_user_profile_id
    )
    or ea.company_id in (
      select company_id
      from public.hr_company_assignments
      where user_profile_id = v_user_profile_id
    )
    or exists (
      select 1
      from public.employee_assignments ea_check
      left join public.stores s_check on s_check.id = ea_check.store_id
      where ea_check.employee_id = e.id
        and (
          ea_check.company_id in (
            select company_id
            from public.hr_company_assignments
            where user_profile_id = v_user_profile_id
          )
          or s_check.company_id in (
            select company_id
            from public.hr_company_assignments
            where user_profile_id = v_user_profile_id
          )
        )
    )
  )
  order by e.created_at desc, e.last_name, e.first_name;
end;
$$;

grant execute on function public.hr_employee_directory(text, text) to anon, authenticated;

-- 3. hr_store_directory
drop function if exists public.hr_store_directory(text, text);

create or replace function public.hr_store_directory(
  p_username text default null,
  p_password text default null
)
returns table (
  store_id uuid,
  store_name text,
  company_id uuid,
  company_name text,
  cluster_id uuid,
  cluster_name text,
  employee_count bigint,
  created_at timestamptz,
  updated_at timestamptz,
  is_active boolean
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_role text;
  v_user_profile_id uuid;
begin
  select up.app_role, up.id
  into v_user_role, v_user_profile_id
  from public.user_profiles up
  where up.auth_user_id = auth.uid()
    and up.is_active = true;

  if not (
    public.is_hr_staff()
    or (
      lower(trim(coalesce(p_username, ''))) = 'hyg_hr'
      and coalesce(p_password, '') = 'hyg_hr2026'
    )
  ) then
    raise exception 'HR access is required.';
  end if;

  return query
  select
    s.id as store_id,
    s.name as store_name,
    s.company_id,
    c.name as company_name,
    cl.id as cluster_id,
    cl.name as cluster_name,
    count(distinct ea.employee_id) filter (
      where ea.is_primary = true
        and ea.effective_to is null
    ),
    s.created_at,
    s.created_at,
    s.is_active
  from public.stores s
  join public.companies c on c.id = s.company_id
  left join public.clusters cl on cl.id = s.cluster_id
  left join public.employee_assignments ea on ea.store_id = s.id
  where s.is_active = true
    and (
      v_user_role is null
      or lower(trim(v_user_role)) not in ('hr', 'admin')
      or not exists (
        select 1
        from public.hr_company_assignments hca
        where hca.user_profile_id = v_user_profile_id
      )
      or s.company_id in (
        select hca.company_id
        from public.hr_company_assignments hca
        where hca.user_profile_id = v_user_profile_id
      )
    )
  group by s.id, s.name, s.company_id, c.name, cl.id, cl.name, s.created_at, s.is_active
  order by c.name, coalesce(cl.name, ''), s.name;
end;
$$;

grant execute on function public.hr_store_directory(text, text) to anon, authenticated;

-- 4. admin_get_all_requests
drop function if exists public.admin_get_all_requests();

create or replace function public.admin_get_all_requests()
returns table (
  request_id uuid,
  request_type_code text,
  request_type_name text,
  status text,
  submitted_at timestamptz,
  final_approved_at timestamptz,
  rejected_at timestamptz,
  rejected_reason text,
  employee_id uuid,
  employee_no text,
  employee_name text,
  employee_photo text,
  department_name text,
  position_name text,
  company_name text,
  store_name text,
  date_from date,
  date_to date,
  time_from time,
  time_to time,
  time_schedule text,
  day_off text,
  payroll_class text,
  transaction_type text,
  total_hours numeric,
  leave_type text,
  leave_category text,
  start_date date,
  end_date date,
  total_days numeric,
  paid_days numeric,
  unpaid_days numeric,
  reason text,
  perk_approval_code text,
  perk_amount numeric,
  perk_discount_amount numeric,
  perk_final_amount numeric,
  perk_benefit text,
  perk_product_name text,
  perk_quantity int,
  approval_summary jsonb
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_role text;
  v_user_profile_id uuid;
begin
  select app_role, id
  into v_user_role, v_user_profile_id
  from public.user_profiles
  where auth_user_id = auth.uid()
    and is_active = true;

  return query
  with all_requests_raw as (
    -- ESARF time + leave + travel order requests
    select
      r.id as request_id,
      rt.code as request_type_code,
      rt.name as request_type_name,
      r.status,
      r.submitted_at,
      r.final_approved_at,
      r.rejected_at,
      r.rejected_reason,
      e.id as employee_id,
      e.employee_no,
      nullif(trim(
        concat_ws(' ',
          e.first_name,
          case when nullif(trim(e.middle_name), '') is not null
               then left(trim(e.middle_name), 1) || '.'
               else null end,
          e.last_name,
          nullif(trim(e.suffix), '')
        )
      ), '') as employee_name,
      e.photo_url as employee_photo,
      d.name as department_name,
      p.name as position_name,
      c.name as company_name,
      s.name as store_name,
      coalesce(trd.date_from, tord.departure_date) as date_from,
      coalesce(trd.date_to, tord.return_date) as date_to,
      coalesce(trd.time_from, tord.departure_time) as time_from,
      coalesce(trd.time_to, tord.return_time) as time_to,
      trd.time_schedule,
      trd.day_off,
      trd.payroll_class,
      coalesce(trd.transaction_type, case when tord.id is not null then 'Travel Order' else null end) as transaction_type,
      trd.total_hours,
      lrd.leave_type,
      lrd.leave_category,
      coalesce(lrd.start_date, tord.departure_date) as start_date,
      coalesce(lrd.end_date, tord.return_date) as end_date,
      lrd.total_days,
      lrd.paid_days,
      lrd.unpaid_days,
      coalesce(
        trd.reason,
        lrd.reason,
        case when tord.id is not null then
          'Destination: ' || coalesce(nullif(tord.destinations, ''), 'Not specified')
          || ' | Purpose: ' || coalesce(nullif(trim(tord.purpose_of_travel), ''), 'Official Travel')
          || case when nullif(trim(tord.purpose_details), '') is not null then ' (' || trim(tord.purpose_details) || ')' else '' end
          || case when nullif(trim(tord.transport_mode), '') is not null then ' | Transport: ' || trim(tord.transport_mode) || case when nullif(trim(tord.plate_no), '') is not null then ' [' || trim(tord.plate_no) || ']' else '' end else '' end
          || case when coalesce(tord.total_budget, 0) > 0 then ' | Budget: PHP ' || to_char(tord.total_budget, 'FM999,999,999.00') else '' end
        else null end
      ) as reason,
      null::text as perk_approval_code,
      null::numeric as perk_amount,
      null::numeric as perk_discount_amount,
      null::numeric as perk_final_amount,
      null::text as perk_benefit,
      null::text as perk_product_name,
      null::int as perk_quantity,
      coalesce(
        (
          select jsonb_agg(
            jsonb_build_object(
              'step_id', ras.id,
              'step_order', ras.step_order,
              'required_level', coalesce(alr.approver_level, ras.required_level),
              'level', coalesce(alr.approver_level, ras.required_level),
              'approver_level', coalesce(alr.approver_level, ras.required_level),
              'status', ras.status,
              'acted_at', ras.acted_at,
              'approved_at', case when ras.status = 'approved' then ras.acted_at else null end,
              'remarks', ras.remarks,
              'skipped_reason', ras.skipped_reason,
              'approver_name', coalesce(
                nullif(trim(
                  concat_ws(' ',
                    ae.first_name,
                    case when nullif(trim(ae.middle_name), '') is not null
                         then left(trim(ae.middle_name), 1) || '.'
                         else null end,
                    ae.last_name,
                    nullif(trim(ae.suffix), '')
                  )
                ), ''),
                nullif(trim(ras.approver_name), '')
              ),
              'approver_position_name', coalesce(ap.name, nullif(trim(ras.approver_position_name), '')),
              'approver_employee_no', coalesce(ae.employee_no, nullif(trim(ras.approver_employee_no), ''))
            )
            order by ras.step_order asc
          )
          from public.request_approval_steps ras
          left join public.employees ae on ae.id = ras.assigned_approver_employee_id
          left join lateral (
            select ea.position_id
            from public.employee_assignments ea
            where ea.employee_id = ae.id
              and ea.is_primary = true
              and ea.effective_from <= current_date
              and (ea.effective_to is null or ea.effective_to >= current_date)
            order by ea.effective_from desc, ea.created_at desc
            limit 1
          ) aa on true
          left join public.positions ap on ap.id = aa.position_id
          left join lateral (
            select alr.approver_level
            from public.approval_level_routes alr
            where alr.requester_level = r.requester_level
              and alr.step_order = ras.step_order
              and (alr.department_id = ea.department_id or alr.department_id is null)
            order by case when alr.department_id = ea.department_id then 0 else 1 end
            limit 1
          ) alr on true
          where ras.request_id = r.id
        ),
        '[]'::jsonb
      ) as approval_summary,
      ea.company_id as _filter_cid
    from public.requests r
    join public.request_types rt on rt.id = r.request_type_id
    join public.employees e on e.id = r.submitted_by_employee_id
    left join public.time_request_details trd on trd.request_id = r.id
    left join public.leave_request_details lrd on lrd.request_id = r.id
    left join public.travel_order_request_details tord on tord.request_id = r.id
    left join lateral (
      select ea.department_id, ea.company_id, ea.store_id, ea.position_id
      from public.employee_assignments ea
      where ea.employee_id = e.id
        and ea.is_primary = true
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
      order by ea.effective_from desc, ea.created_at desc
      limit 1
    ) ea on true
    left join public.departments d on d.id = ea.department_id
    left join public.positions p on p.id = ea.position_id
    left join public.companies c on c.id = ea.company_id
    left join public.stores s on s.id = ea.store_id

    union all

    -- Perk requests (discount / charge)
    select
      pr.id as request_id,
      pr.form_type as request_type_code,
      pr.request_label as request_type_name,
      case when pr.status = 'pending_verification' then 'pending' else pr.status end as status,
      pr.created_at as submitted_at,
      pr.approved_at as final_approved_at,
      null::timestamptz as rejected_at,
      null::text as rejected_reason,
      coalesce(e.id, pr.submitted_by_employee_id, up.employee_id) as employee_id,
      coalesce(e.employee_no, '—') as employee_no,
      coalesce(
        nullif(trim(
          concat_ws(' ',
            e.first_name,
            case when nullif(trim(e.middle_name), '') is not null
                 then left(trim(e.middle_name), 1) || '.'
                 else null end,
            e.last_name,
            nullif(trim(e.suffix), '')
          )
        ), ''),
        up.username,
        pr.email,
        'Employee'
      ) as employee_name,
      e.photo_url as employee_photo,
      coalesce(d.name, '—') as department_name,
      coalesce(p.name, '—') as position_name,
      coalesce(c.name, '—') as company_name,
      coalesce(s.name, '—') as store_name,
      pr.transaction_date as date_from,
      pr.transaction_date as date_to,
      null::time as time_from,
      null::time as time_to,
      null::text as time_schedule,
      null::text as day_off,
      null::text as payroll_class,
      pr.request_label as transaction_type,
      null::numeric as total_hours,
      null::text as leave_type,
      null::text as leave_category,
      null::date as start_date,
      null::date as end_date,
      null::numeric as total_days,
      null::numeric as paid_days,
      null::numeric as unpaid_days,
      pr.product_name as reason,
      pr.approval_code as perk_approval_code,
      pr.amount as perk_amount,
      round(pr.amount - pr.final_amount, 2) as perk_discount_amount,
      pr.final_amount as perk_final_amount,
      case
        when pr.discount_applies then '15% shared cash/credit discount'
        else 'Employee charge'
      end as perk_benefit,
      pr.product_name as perk_product_name,
      pr.quantity as perk_quantity,
      jsonb_build_array(jsonb_build_object(
        'step_order', 1,
        'required_level', 1,
        'position_level', null,
        'level', 1,
        'approver_level', 1,
        'status', pr.status,
        'acted_at', pr.approved_at,
        'approved_at', pr.approved_at,
        'remarks', null,
        'skipped_reason', null,
        'approver_name', 'Email code verified',
        'approver_position_name', null,
        'approver_employee_no', null
      )) as approval_summary,
      ea.company_id as _filter_cid
    from public.employee_perk_requests pr
    left join public.user_profiles up on up.id = pr.submitted_by_user_id
    left join public.employees e on e.id = coalesce(pr.submitted_by_employee_id, up.employee_id)
    left join lateral (
      select ea.department_id, ea.company_id, ea.store_id, ea.position_id
      from public.employee_assignments ea
      where ea.employee_id = coalesce(e.id, pr.submitted_by_employee_id, up.employee_id)
      order by
        case when ea.is_primary = true then 0 else 1 end,
        case when ea.effective_to is null or ea.effective_to >= current_date then 0 else 1 end,
        ea.effective_from desc,
        ea.created_at desc
      limit 1
    ) ea on true
    left join public.departments d on d.id = ea.department_id
    left join public.positions p on p.id = ea.position_id
    left join public.companies c on c.id = ea.company_id
    left join public.stores s on s.id = ea.store_id
  )
  select
    ar.request_id, ar.request_type_code, ar.request_type_name, ar.status,
    ar.submitted_at, ar.final_approved_at, ar.rejected_at, ar.rejected_reason,
    ar.employee_id, ar.employee_no, ar.employee_name, ar.employee_photo,
    ar.department_name, ar.position_name, ar.company_name, ar.store_name,
    ar.date_from, ar.date_to, ar.time_from, ar.time_to,
    ar.time_schedule, ar.day_off, ar.payroll_class, ar.transaction_type, ar.total_hours,
    ar.leave_type, ar.leave_category, ar.start_date, ar.end_date,
    ar.total_days, ar.paid_days, ar.unpaid_days, ar.reason,
    ar.perk_approval_code, ar.perk_amount, ar.perk_discount_amount, ar.perk_final_amount,
    ar.perk_benefit, ar.perk_product_name, ar.perk_quantity,
    ar.approval_summary
  from all_requests_raw ar
  where (
    v_user_role is null
    or lower(trim(v_user_role)) not in ('hr', 'admin')
    or not exists (
      select 1
      from public.hr_company_assignments
      where user_profile_id = v_user_profile_id
    )
    or ar._filter_cid in (
      select company_id
      from public.hr_company_assignments
      where user_profile_id = v_user_profile_id
    )
  )
  order by ar.submitted_at desc nulls last;
end;
$$;

grant execute on function public.admin_get_all_requests() to authenticated, anon, service_role;

-- 5. admin_registered_users (and admin_get_registered_users wrapper delegates to it)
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
    and up.app_role in ('hr', 'admin', 'super_admin')
    and up.is_active = true;

  if v_profile.id is null then
    raise exception 'Admin access is required.';
  end if;

  -- Ensure leave balances are synced for all registered users linked to employees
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
  order by up.created_at desc, up.username nulls last;
end;
$$;

grant execute on function public.admin_registered_users() to authenticated;

notify pgrst, 'reload schema';
