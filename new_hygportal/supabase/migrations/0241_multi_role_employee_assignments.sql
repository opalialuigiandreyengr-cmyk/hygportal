-- Migration 0241: Support multiple (Company, Department, Position) role assignments per employee
-- Allows an employee (e.g. Area Manager in Operations + Marketing Head in Marketing) to hold
-- secondary employee_assignments (is_primary = false) and be matched by approval routes & workflows.

-- ============================================================================
-- 1. RPC: hr_get_employee_role_assignments
-- ============================================================================
drop function if exists public.hr_get_employee_role_assignments(text, text, uuid);

create or replace function public.hr_get_employee_role_assignments(
  p_username text default null,
  p_password text default null,
  p_employee_id uuid default null
)
returns table (
  assignment_id uuid,
  company_id uuid,
  company_name text,
  department_id uuid,
  department_name text,
  position_id uuid,
  position_name text,
  is_primary boolean
)
language plpgsql
security definer
set search_path = public
as $$
begin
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
    ea.id as assignment_id,
    c.id as company_id,
    c.name as company_name,
    d.id as department_id,
    coalesce(d.name, '') as department_name,
    p.id as position_id,
    p.name as position_name,
    ea.is_primary
  from public.employee_assignments ea
  join public.companies c on c.id = ea.company_id
  left join public.departments d on d.id = ea.department_id
  join public.positions p on p.id = ea.position_id
  where ea.employee_id = p_employee_id
    and ea.is_primary = false
    and (ea.effective_to is null or ea.effective_to >= current_date)
  order by ea.created_at asc;
end;
$$;

grant execute on function public.hr_get_employee_role_assignments(text, text, uuid) to anon, authenticated;

-- ============================================================================
-- 2. RPC: hr_set_employee_role_assignments
-- ============================================================================
drop function if exists public.hr_set_employee_role_assignments(text, text, uuid, jsonb);

create or replace function public.hr_set_employee_role_assignments(
  p_username text default null,
  p_password text default null,
  p_employee_id uuid default null,
  p_assignments jsonb default '[]'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_primary public.employee_assignments;
  v_item jsonb;
  v_company_id uuid;
  v_department_id uuid;
  v_position_id uuid;
  v_function_id uuid;
  v_fallback_function_id uuid;
begin
  if not (
    public.is_hr_staff()
    or (
      lower(trim(coalesce(p_username, ''))) = 'hyg_hr'
      and coalesce(p_password, '') = 'hyg_hr2026'
    )
  ) then
    raise exception 'HR access is required.';
  end if;

  if p_employee_id is null then
    raise exception 'Employee ID is required.';
  end if;

  select *
  into v_primary
  from public.employee_assignments ea
  where ea.employee_id = p_employee_id
    and ea.is_primary = true
  order by ea.effective_from desc, ea.created_at desc
  limit 1;

  select f.id
  into v_fallback_function_id
  from public.functions f
  order by f.name asc
  limit 1;

  -- Replace all secondary assignments for this employee
  delete from public.employee_assignments
  where employee_id = p_employee_id
    and is_primary = false;

  if p_assignments is null or jsonb_typeof(p_assignments) <> 'array' then
    return;
  end if;

  for v_item in select * from jsonb_array_elements(p_assignments)
  loop
    v_company_id := null;
    v_department_id := null;
    v_position_id := null;
    v_function_id := null;

    select c.id into v_company_id
    from public.companies c
    where lower(trim(c.name)) = lower(trim(coalesce(v_item->>'company_name', '')))
    limit 1;

    if nullif(trim(coalesce(v_item->>'department_name', '')), '') is not null then
      select d.id, d.function_id into v_department_id, v_function_id
      from public.departments d
      where lower(trim(d.name)) = lower(trim(v_item->>'department_name'))
      limit 1;
    end if;

    select p.id into v_position_id
    from public.positions p
    where lower(trim(p.name)) = lower(trim(coalesce(v_item->>'position_name', '')))
    limit 1;

    if v_company_id is null or v_position_id is null then
      continue;
    end if;

    -- Skip if identical to primary assignment
    if v_primary.id is not null
       and v_primary.company_id = v_company_id
       and v_primary.department_id is not distinct from v_department_id
       and v_primary.position_id = v_position_id then
      continue;
    end if;

    -- Skip if already inserted as a secondary assignment
    if exists (
      select 1
      from public.employee_assignments existing_ea
      where existing_ea.employee_id = p_employee_id
        and existing_ea.is_primary = false
        and existing_ea.company_id = v_company_id
        and existing_ea.department_id is not distinct from v_department_id
        and existing_ea.position_id = v_position_id
        and (existing_ea.effective_to is null or existing_ea.effective_to >= current_date)
    ) then
      continue;
    end if;

    v_function_id := coalesce(v_function_id, v_primary.function_id, v_fallback_function_id);

    insert into public.employee_assignments (
      employee_id,
      company_id,
      department_id,
      position_id,
      function_id,
      effective_from,
      is_primary
    ) values (
      p_employee_id,
      v_company_id,
      v_department_id,
      v_position_id,
      v_function_id,
      coalesce(v_primary.effective_from, current_date),
      false
    );
  end loop;
end;
$$;

grant execute on function public.hr_set_employee_role_assignments(text, text, uuid, jsonb) to anon, authenticated;

-- ============================================================================
-- 3. Update hr_admin_authority_candidates to include all active assignments
-- ============================================================================
drop function if exists public.hr_admin_authority_candidates(text, text);

create or replace function public.hr_admin_authority_candidates(
  p_username text default null,
  p_password text default null
)
returns table (
  employee_id uuid,
  employee_no text,
  full_name text,
  position_id uuid,
  position_name text,
  position_level int,
  function_id uuid,
  function_name text,
  area_id uuid,
  area_name text,
  cluster_id uuid,
  cluster_name text,
  store_id uuid,
  store_name text,
  company_id uuid,
  company_name text,
  department_id uuid,
  department_name text,
  current_authority_level int
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.hr_admin_has_access(p_username, p_password) then
    raise exception 'Admin access is required.';
  end if;

  return query
  select
    e.id,
    e.employee_no,
    trim(concat_ws(' ', e.first_name, e.middle_name, e.last_name, e.suffix)) as full_name,
    p.id as position_id,
    p.name as position_name,
    coalesce(p.authority_level, 1) as position_level,
    f.id as function_id,
    f.name as function_name,
    scope_a.id as area_id,
    coalesce(scope_a.name, 'N/A') as area_name,
    scope_cl.id as cluster_id,
    coalesce(scope_cl.name, 'N/A') as cluster_name,
    scope_s.id as store_id,
    coalesce(scope_s.name, 'N/A') as store_name,
    c.id as company_id,
    c.name as company_name,
    d.id as department_id,
    d.name as department_name,
    coalesce(aa.authority_level, p.authority_level, 1) as current_authority_level
  from public.employees e
  join public.employee_assignments ea
    on ea.employee_id = e.id
   and ea.effective_from <= current_date
   and (ea.effective_to is null or ea.effective_to >= current_date)
  join public.positions p on p.id = ea.position_id
  join public.functions f on f.id = ea.function_id
  join public.companies c on c.id = ea.company_id
  left join public.departments d on d.id = ea.department_id
  left join lateral (
    select
      current_aa.authority_level,
      current_aa.area_id,
      current_aa.cluster_id,
      current_aa.store_id
    from public.authority_assignments current_aa
    where current_aa.employee_id = e.id
      and current_aa.function_id = ea.function_id
      and current_aa.is_active = true
      and current_aa.effective_to is null
    order by current_aa.created_at desc
    limit 1
  ) aa on true
  left join public.stores scope_s on scope_s.id = coalesce(aa.store_id, ea.store_id)
  left join public.clusters scope_cl on scope_cl.id = coalesce(aa.cluster_id, ea.cluster_id, scope_s.cluster_id)
  left join public.areas scope_a on scope_a.id = coalesce(aa.area_id, ea.area_id, scope_s.area_id, scope_cl.area_id)
  where e.employment_status = 'active'
  order by e.last_name, e.first_name, ea.is_primary desc, ea.created_at asc;
end;
$$;

grant execute on function public.hr_admin_authority_candidates(text, text) to anon, authenticated;

-- ============================================================================
-- 4. Update hr_admin_store_route_scopes to include secondary assignments
-- ============================================================================
drop function if exists public.hr_admin_store_route_scopes(text, text);

create or replace function public.hr_admin_store_route_scopes(
  p_username text default null,
  p_password text default null
)
returns table (
  department_id uuid,
  department_name text,
  store_id uuid,
  store_name text,
  area_id uuid,
  area_name text,
  cluster_id uuid,
  cluster_name text,
  route_approvers jsonb
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.hr_admin_has_access(p_username, p_password) then
    raise exception 'Admin access is required.';
  end if;

  return query
  with store_scopes as (
    select distinct
      d.id as department_id,
      d.name as department_name,
      s.id as store_id,
      s.name as store_name,
      s.company_id as company_id,
      coalesce(s.area_id, cl.area_id) as area_id,
      coalesce(a.name, 'Unassigned Area') as area_name,
      s.cluster_id as cluster_id,
      coalesce(cl.name, 'Unassigned Cluster') as cluster_name
    from public.departments d
    cross join public.stores s
    left join public.clusters cl on cl.id = s.cluster_id
    left join public.areas a on a.id = coalesce(s.area_id, cl.area_id)
    where d.is_active = true
      and s.is_active = true
      and (
        exists (
          select 1
          from public.company_department_approval_ladders cdal
          where cdal.company_id = s.company_id
            and cdal.department_id = d.id
            and cdal.authority_level > 1
        )
        or (
          not (
            lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%du99%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%7-eleven%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%7 eleven%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%chatime%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%icebergs%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%taters%'
            or lower(coalesce((select c.name from public.companies c where c.id = s.company_id), '')) like '%savore%'
          )
          and not exists (
            select 1
            from public.company_department_approval_ladders cdal
            where cdal.company_id = s.company_id
              and cdal.department_id = d.id
          )
          and exists (
            select 1
            from public.department_approval_ladders dal
            where dal.department_id = d.id
              and dal.authority_level > 1
          )
        )
      )
      and (
        exists (
          select 1 from public.employee_assignments ea
          where ea.department_id = d.id and ea.store_id = s.id and ea.is_primary = true and ea.effective_to is null
        )
        or exists (
          select 1 from public.employee_store_assignments esa
          join public.employee_assignments ea on ea.employee_id = esa.employee_id
          where ea.department_id = d.id and esa.store_id = s.id
        )
      )
  )
  select
    scope.department_id,
    scope.department_name,
    scope.store_id,
    scope.store_name,
    scope.area_id,
    scope.area_name,
    scope.cluster_id,
    scope.cluster_name,
    coalesce((
      select jsonb_object_agg(level_approvers.level_key, level_approvers.names)
      from (
        select
          l.authority_level::text as level_key,
          coalesce(
            (
              select jsonb_agg(named_approvers.full_name order by named_approvers.full_name)
              from (
                select distinct
                  upper(trim(concat_ws(' ', e.first_name, e.middle_name, e.last_name, e.suffix))) as full_name
                from public.employees e
                join public.employee_assignments ea
                  on ea.employee_id = e.id
                 and ea.effective_from <= current_date
                 and (ea.effective_to is null or ea.effective_to >= current_date)
                join public.positions p on p.id = ea.position_id
                left join public.stores employee_store on employee_store.id = ea.store_id
                left join public.clusters employee_cluster
                  on employee_cluster.id = coalesce(ea.cluster_id, employee_store.cluster_id)
                left join lateral (
                  select current_aa.*
                  from public.authority_assignments current_aa
                  where current_aa.employee_id = e.id
                    and current_aa.function_id = ea.function_id
                    and current_aa.is_active = true
                    and current_aa.effective_from <= current_date
                    and (current_aa.effective_to is null or current_aa.effective_to >= current_date)
                  order by current_aa.created_at desc
                  limit 1
                ) aa on true
                where e.employment_status = 'active'
                  and coalesce(aa.authority_level, p.authority_level, 1) = l.authority_level
                  and (
                    l.approver_position_id is null
                    or ea.position_id = l.approver_position_id
                  )
                  and (
                    (
                      l.authority_level = 2
                      and (
                        scope.company_id is null
                        or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                      )
                      and (
                        coalesce(ea.store_id, aa.store_id) = scope.store_id
                        or exists (
                          select 1 from public.employee_store_assignments esa
                          where esa.employee_id = e.id
                            and esa.store_id = scope.store_id
                        )
                      )
                    )
                    or (
                      l.authority_level = 4
                      and (
                        (
                          (lower(trim(scope.department_name)) = 'operations' or lower(trim(p.name)) like '%cluster%')
                          and scope.cluster_id is not null
                          and coalesce(ea.cluster_id, employee_store.cluster_id, aa.cluster_id) = scope.cluster_id
                        )
                        or (
                          lower(trim(scope.department_name)) <> 'operations'
                          and lower(trim(p.name)) not like '%cluster%'
                          and (
                            scope.company_id is null
                            or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                          )
                        )
                      )
                    )
                    or (
                      l.authority_level = 5
                      and (
                        (
                          (lower(trim(scope.department_name)) = 'operations' or lower(trim(p.name)) like '%area%')
                          and scope.area_id is not null
                          and (
                            scope.company_id is null
                            or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                          )
                          and coalesce(ea.area_id, employee_store.area_id, employee_cluster.area_id, aa.area_id) = scope.area_id
                        )
                        or (
                          lower(trim(scope.department_name)) <> 'operations'
                          and lower(trim(p.name)) not like '%area%'
                          and (
                            scope.company_id is null
                            or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                          )
                        )
                      )
                    )
                    or (
                      l.authority_level = 8
                    )
                    or (
                      l.authority_level not in (2, 4, 5, 8)
                      and coalesce(ea.company_id, aa.company_id) = scope.company_id
                    )
                  )
              ) named_approvers
            ),
            case when l.authority_level = 2 then (
              select jsonb_agg(asm_approvers.full_name order by asm_approvers.full_name)
              from (
                select distinct
                  upper(trim(concat_ws(' ', e.first_name, e.middle_name, e.last_name, e.suffix))) || ' (ASM)' as full_name
                from public.employees e
                join public.employee_assignments ea
                  on ea.employee_id = e.id
                 and ea.effective_from <= current_date
                 and (ea.effective_to is null or ea.effective_to >= current_date)
                join public.positions p on p.id = ea.position_id
                left join public.stores employee_store on employee_store.id = ea.store_id
                left join lateral (
                  select current_aa.*
                  from public.authority_assignments current_aa
                  where current_aa.employee_id = e.id
                    and current_aa.function_id = ea.function_id
                    and current_aa.is_active = true
                    and current_aa.effective_from <= current_date
                    and (current_aa.effective_to is null or current_aa.effective_to >= current_date)
                  order by current_aa.created_at desc
                  limit 1
                ) aa on true
                where e.employment_status = 'active'
                  and (
                    scope.company_id is null
                    or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                  )
                  and (
                    lower(trim(p.name)) in ('assistant store manager', 'assistant store manager (asm)', 'acting store manager')
                    or lower(trim(p.name)) like '%assistant store manager%'
                  )
                  and (
                    coalesce(ea.store_id, aa.store_id) = scope.store_id
                    or exists (
                      select 1 from public.employee_store_assignments esa
                      where esa.employee_id = e.id
                        and esa.store_id = scope.store_id
                    )
                  )
              ) asm_approvers
            ) else null end,
            '[]'::jsonb
          ) as names
        from (
          select cdal.authority_level, cdal.approver_position_id
          from public.company_department_approval_ladders cdal
          where cdal.company_id = scope.company_id
            and cdal.department_id = scope.department_id
            and cdal.authority_level > 1
          union all
          select dal.authority_level, dal.approver_position_id
          from public.department_approval_ladders dal
          left join public.companies comp on comp.id = scope.company_id
          where dal.department_id = scope.department_id
            and dal.authority_level > 1
            and not (
              lower(coalesce(comp.name, '')) like '%du99%'
              or lower(coalesce(comp.name, '')) like '%7-eleven%'
              or lower(coalesce((select c.name from public.companies c where c.id = scope.company_id), '')) like '%7 eleven%'
              or lower(coalesce(comp.name, '')) like '%chatime%'
              or lower(coalesce(comp.name, '')) like '%icebergs%'
              or lower(coalesce(comp.name, '')) like '%taters%'
              or lower(coalesce(comp.name, '')) like '%savore%'
            )
            and not exists (
              select 1
              from public.company_department_approval_ladders cdal
              where cdal.company_id = scope.company_id
                and cdal.department_id = scope.department_id
            )
        ) l
      ) level_approvers
    ), '{}'::jsonb) as route_approvers
  from store_scopes scope
  order by scope.department_name, scope.store_name;
end;
$$;

grant execute on function public.hr_admin_store_route_scopes(text, text) to anon, authenticated;

-- ============================================================================
-- 5. Update find_request_approver to match both primary and secondary roles
-- ============================================================================
do $$
declare
  r record;
begin
  for r in
    select oid::regprocedure as sig
    from pg_proc
    where proname = 'find_request_approver'
      and pronamespace = 'public'::regnamespace
  loop
    execute format('drop function if exists %s;', r.sig);
  end loop;
end;
$$;

create or replace function public.find_request_approver(
  p_assignment_id uuid,
  p_required_function_id uuid,
  p_starting_level int,
  p_requester_employee_id uuid,
  p_used_employee_ids uuid[] default '{}'
)
returns table (
  approver_employee_id uuid,
  approver_user_profile_id uuid,
  resolved_level int
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.employee_assignments;
  v_requester_level int;
  v_search_start_level int;
  v_level int;
  v_authority public.authority_assignments;
  v_required_position_id uuid;
  v_required_position_name text;
  v_assignment_department_name text;
  v_has_configured_ladder boolean := false;
  v_authority_store_id uuid;
  v_authority_cluster_id uuid;
  v_authority_area_id uuid;
begin
  select *
  into v_assignment
  from public.employee_assignments
  where id = p_assignment_id;

  if v_assignment.id is null then
    return;
  end if;

  -- 1. Resolve store, cluster, and area for the requester assignment
  if v_assignment.store_id is not null then
    select
      coalesce(s.area_id, cl.area_id, v_assignment.area_id),
      coalesce(s.cluster_id, v_assignment.cluster_id)
    into v_assignment.area_id, v_assignment.cluster_id
    from public.stores s
    left join public.clusters cl on cl.id = s.cluster_id
    where s.id = v_assignment.store_id;
  elsif v_assignment.cluster_id is not null then
    select coalesce(cl.area_id, v_assignment.area_id)
    into v_assignment.area_id
    from public.clusters cl
    where cl.id = v_assignment.cluster_id;
  end if;

  if v_assignment.area_id is null then
    select aa.area_id
    into v_assignment.area_id
    from public.authority_assignments aa
    where aa.employee_id = v_assignment.employee_id
      and aa.area_id is not null
      and aa.is_active = true
      and aa.effective_from <= current_date
      and (aa.effective_to is null or aa.effective_to >= current_date)
    order by aa.created_at desc
    limit 1;
  end if;

  if v_assignment.cluster_id is null then
    select aa.cluster_id
    into v_assignment.cluster_id
    from public.authority_assignments aa
    where aa.employee_id = v_assignment.employee_id
      and aa.cluster_id is not null
      and aa.is_active = true
      and aa.effective_from <= current_date
      and (aa.effective_to is null or aa.effective_to >= current_date)
    order by aa.created_at desc
    limit 1;
  end if;

  select p.authority_level
  into v_requester_level
  from public.positions p
  where p.id = v_assignment.position_id
  limit 1;

  v_search_start_level := greatest(
    coalesce(p_starting_level, 1),
    coalesce(v_requester_level, 0) + 1
  );

  select d.name
  into v_assignment_department_name
  from public.departments d
  where d.id = v_assignment.department_id
  limit 1;

  for v_level in v_search_start_level..8 loop
    v_required_position_id := null;
    v_required_position_name := null;
    v_has_configured_ladder := false;

    -- Prefer per-company ladder if configured, else global department ladder
    select l.approver_position_id
    into v_required_position_id
    from public.company_department_approval_ladders l
    where l.company_id = v_assignment.company_id
      and l.department_id = v_assignment.department_id
      and l.authority_level = v_level
    limit 1;

    if found then
      v_has_configured_ladder := true;
    else
      select l.approver_position_id
      into v_required_position_id
      from public.department_approval_ladders l
      where l.department_id = v_assignment.department_id
        and l.authority_level = v_level
      limit 1;

      if found then
        v_has_configured_ladder := true;
      end if;
    end if;

    if v_required_position_id is not null then
      select p.name into v_required_position_name
      from public.positions p
      where p.id = v_required_position_id
      limit 1;
    end if;

    for v_authority in
      select aa.*
      from public.authority_assignments aa
      where aa.authority_level = v_level
        and (
          v_has_configured_ladder
          or v_level >= 7
          or aa.function_id = p_required_function_id
        )
        and (
          v_required_position_id is null
          or exists (
            select 1
            from public.employee_assignments ea
            where ea.employee_id = aa.employee_id
              and ea.position_id = v_required_position_id
              and ea.effective_from <= current_date
              and (ea.effective_to is null or ea.effective_to >= current_date)
          )
        )
        and aa.is_active = true
        and aa.effective_from <= current_date
        and (aa.effective_to is null or aa.effective_to >= current_date)
        and aa.employee_id <> p_requester_employee_id
        and not (aa.employee_id = any(p_used_employee_ids))
        and exists (
          select 1 from public.employees e
          left join public.user_profiles up on up.employee_id = e.id
          left join auth.users au on au.id = up.auth_user_id
          where e.id = aa.employee_id
            and lower(trim(coalesce(e.employment_status, 'active'))) not in ('banned', 'inactive', 'terminated', 'resigned')
            and coalesce(up.is_active, true) = true
            and (au.banned_until is null or au.banned_until <= now())
        )
      order by
        case when exists (
          select 1 from public.employee_assignments ea_d
          where ea_d.employee_id = aa.employee_id
            and ea_d.department_id = v_assignment.department_id
            and ea_d.effective_from <= current_date
            and (ea_d.effective_to is null or ea_d.effective_to >= current_date)
        ) then 0 else 1 end,
        case when exists (
          select 1 from public.employee_assignments ea_c
          where ea_c.employee_id = aa.employee_id
            and ea_c.company_id = v_assignment.company_id
            and ea_c.effective_from <= current_date
            and (ea_c.effective_to is null or ea_c.effective_to >= current_date)
        ) then 0 else 1 end,
        aa.created_at asc
    loop
      v_authority_store_id := v_authority.store_id;
      v_authority_cluster_id := v_authority.cluster_id;
      v_authority_area_id := v_authority.area_id;

      select
        coalesce(ea.store_id, v_authority_store_id),
        coalesce(ea.cluster_id, s.cluster_id, v_authority_cluster_id),
        coalesce(ea.area_id, s.area_id, cl.area_id, v_authority_area_id)
      into v_authority_store_id, v_authority_cluster_id, v_authority_area_id
      from public.employee_assignments ea
      left join public.stores s on s.id = ea.store_id
      left join public.clusters cl on cl.id = coalesce(ea.cluster_id, s.cluster_id)
      where ea.employee_id = v_authority.employee_id
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
      order by
        case when v_required_position_id is not null and ea.position_id = v_required_position_id then 0 else 1 end,
        case when ea.department_id = v_assignment.department_id then 0 else 1 end,
        ea.is_primary desc,
        ea.created_at desc
      limit 1;

      v_authority.store_id := v_authority_store_id;
      v_authority.cluster_id := v_authority_cluster_id;
      v_authority.area_id := v_authority_area_id;

      if (
        v_has_configured_ladder
        and (
          (
            v_level = 2 and (
              (
                v_authority.store_id is null
                and not exists (
                  select 1 from public.employee_store_assignments esa
                  where esa.employee_id = v_authority.employee_id
                )
              )
              or (
                v_assignment.store_id is not null
                and (
                  v_authority.store_id = v_assignment.store_id
                  or exists (
                    select 1 from public.employee_store_assignments esa
                    where esa.employee_id = v_authority.employee_id
                      and esa.store_id = v_assignment.store_id
                  )
                )
              )
            )
          )
          or (
            v_level = 4 and (
              (
                lower(trim(coalesce(v_assignment_department_name, ''))) <> 'operations'
                and lower(trim(coalesce(v_required_position_name, ''))) not like '%cluster%'
              )
              or v_authority.cluster_id is null
              or (
                v_assignment.cluster_id is not null
                and v_authority.cluster_id = v_assignment.cluster_id
              )
            )
          )
          or (
            v_level = 5 and (
              (
                lower(trim(coalesce(v_assignment_department_name, ''))) <> 'operations'
                and lower(trim(coalesce(v_required_position_name, ''))) not like '%area%'
              )
              or v_authority.area_id is null
              or (
                v_assignment.area_id is not null
                and v_authority.area_id = v_assignment.area_id
              )
            )
          )
          or v_level not in (2, 4, 5)
        )
      )
        or (
          not v_has_configured_ladder
          and (
            v_level >= 7
            or public.scope_matches_assignment(v_level, v_assignment, v_authority)
          )
        ) then
        approver_employee_id := v_authority.employee_id;
        select up.id
        into approver_user_profile_id
        from public.user_profiles up
        where up.employee_id = v_authority.employee_id
        limit 1;
        resolved_level := v_level;
        return next;
        return;
      end if;
    end loop;

    -- Fallback: check matching position in employee_assignments (primary or secondary)
    if v_required_position_id is not null then
      select ea.employee_id, up.id
      into approver_employee_id, approver_user_profile_id
      from public.employee_assignments ea
      left join public.stores s on s.id = ea.store_id
      left join public.clusters cl on cl.id = coalesce(ea.cluster_id, s.cluster_id)
      left join public.user_profiles up on up.employee_id = ea.employee_id
      where ea.position_id = v_required_position_id
        and ea.employee_id <> p_requester_employee_id
        and not (ea.employee_id = any(p_used_employee_ids))
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
        and (
          (
            v_level = 2 and (
              (
                ea.store_id is null
                and not exists (
                  select 1 from public.employee_store_assignments esa
                  where esa.employee_id = ea.employee_id
                )
              )
              or (
                v_assignment.store_id is not null
                and (
                  ea.store_id = v_assignment.store_id
                  or exists (
                    select 1 from public.employee_store_assignments esa
                    where esa.employee_id = ea.employee_id
                      and esa.store_id = v_assignment.store_id
                  )
                )
              )
            )
          )
          or (
            v_level = 4 and (
              (
                lower(trim(coalesce(v_assignment_department_name, ''))) <> 'operations'
                and lower(trim(coalesce(v_required_position_name, ''))) not like '%cluster%'
              )
              or coalesce(ea.cluster_id, s.cluster_id) is null
              or (
                v_assignment.cluster_id is not null
                and coalesce(ea.cluster_id, s.cluster_id) = v_assignment.cluster_id
              )
            )
          )
          or (
            v_level = 5 and (
              (
                lower(trim(coalesce(v_assignment_department_name, ''))) <> 'operations'
                and lower(trim(coalesce(v_required_position_name, ''))) not like '%area%'
              )
              or coalesce(ea.area_id, s.area_id, cl.area_id) is null
              or (
                v_assignment.area_id is not null
                and coalesce(ea.area_id, s.area_id, cl.area_id) = v_assignment.area_id
              )
            )
          )
          or v_level not in (2, 4, 5)
        )
        and exists (
          select 1 from public.employees e
          left join public.user_profiles up2 on up2.employee_id = e.id
          left join auth.users au on au.id = up2.auth_user_id
          where e.id = ea.employee_id
            and lower(trim(coalesce(e.employment_status, 'active'))) not in ('banned', 'inactive', 'terminated', 'resigned')
            and coalesce(up2.is_active, true) = true
            and (au.banned_until is null or au.banned_until <= now())
        )
      order by
        case when ea.department_id = v_assignment.department_id then 0 else 1 end,
        case when ea.company_id = v_assignment.company_id then 0 else 1 end,
        case when ea.store_id = v_assignment.store_id then 0 else 1 end,
        ea.is_primary desc,
        ea.created_at asc
      limit 1;

      if approver_employee_id is not null then
        resolved_level := v_level;
        return next;
        return;
      end if;
    end if;

    -- Level 2 fallback (Operations): Assistant Store Manager
    if approver_employee_id is null and v_level = 2 and v_assignment.store_id is not null then
      select aa.employee_id, up.id
      into approver_employee_id, approver_user_profile_id
      from public.authority_assignments aa
      join public.employee_assignments ea
        on ea.employee_id = aa.employee_id
       and ea.effective_from <= current_date
       and (ea.effective_to is null or ea.effective_to >= current_date)
      join public.positions pos on pos.id = ea.position_id
      left join public.user_profiles up on up.employee_id = aa.employee_id
      where (
        lower(trim(pos.name)) in ('assistant store manager', 'assistant store manager (asm)', 'acting store manager')
        or lower(trim(pos.name)) like '%assistant store manager%'
      )
        and aa.is_active = true
        and aa.effective_from <= current_date
        and (aa.effective_to is null or aa.effective_to >= current_date)
        and aa.employee_id <> p_requester_employee_id
        and not (aa.employee_id = any(p_used_employee_ids))
        and (
          aa.store_id = v_assignment.store_id
          or ea.store_id = v_assignment.store_id
          or exists (
            select 1 from public.employee_store_assignments esa
            where esa.employee_id = aa.employee_id
              and esa.store_id = v_assignment.store_id
          )
        )
        and exists (
          select 1 from public.employees e
          left join public.user_profiles up2 on up2.employee_id = e.id
          left join auth.users au on au.id = up2.auth_user_id
          where e.id = aa.employee_id
            and lower(trim(coalesce(e.employment_status, 'active'))) not in ('banned', 'inactive', 'terminated', 'resigned')
            and coalesce(up2.is_active, true) = true
            and (au.banned_until is null or au.banned_until <= now())
        )
      order by
        case when ea.store_id = v_assignment.store_id then 0 else 1 end,
        ea.is_primary desc,
        aa.created_at asc
      limit 1;

      if approver_employee_id is not null then
        resolved_level := v_level;
        return next;
        return;
      end if;

      select ea.employee_id, up.id
      into approver_employee_id, approver_user_profile_id
      from public.employee_assignments ea
      join public.positions pos on pos.id = ea.position_id
      left join public.user_profiles up on up.employee_id = ea.employee_id
      where (
        lower(trim(pos.name)) in ('assistant store manager', 'assistant store manager (asm)', 'acting store manager')
        or lower(trim(pos.name)) like '%assistant store manager%'
      )
        and ea.employee_id <> p_requester_employee_id
        and not (ea.employee_id = any(p_used_employee_ids))
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
        and (
          ea.store_id = v_assignment.store_id
          or exists (
            select 1 from public.employee_store_assignments esa
            where esa.employee_id = ea.employee_id
              and esa.store_id = v_assignment.store_id
          )
        )
        and exists (
          select 1 from public.employees e
          left join public.user_profiles up2 on up2.employee_id = e.id
          left join auth.users au on au.id = up2.auth_user_id
          where e.id = ea.employee_id
            and lower(trim(coalesce(e.employment_status, 'active'))) not in ('banned', 'inactive', 'terminated', 'resigned')
            and coalesce(up2.is_active, true) = true
            and (au.banned_until is null or au.banned_until <= now())
        )
      order by
        case when ea.store_id = v_assignment.store_id then 0 else 1 end,
        ea.is_primary desc,
        ea.created_at asc
      limit 1;

      if approver_employee_id is not null then
        resolved_level := v_level;
        return next;
        return;
      end if;
    end if;
  end loop;
end;
$$;

grant execute on function public.find_request_approver(uuid, uuid, int, uuid, uuid[]) to authenticated, anon, service_role;

-- ============================================================================
-- 6. Update hr_department_directory and admin_department_position_catalog
--    so secondary role assignments are reflected on the Departments screen
-- ============================================================================
drop function if exists public.hr_department_directory(text, text);

create or replace function public.hr_department_directory(
  p_username text default null,
  p_password text default null
)
returns table (
  department_id uuid,
  department_name text,
  employee_count bigint,
  created_at timestamptz,
  updated_at timestamptz,
  is_active boolean
)
language plpgsql
security definer
set search_path = public
as $$
begin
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
    d.id as department_id,
    d.name as department_name,
    count(distinct ea.employee_id) filter (
      where ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
    ) as employee_count,
    d.created_at,
    d.created_at as updated_at,
    d.is_active
  from public.departments d
  left join public.employee_assignments ea
    on ea.department_id = d.id
  where d.is_active = true
  group by d.id, d.name, d.created_at, d.is_active
  order by d.name;
end;
$$;

grant execute on function public.hr_department_directory(text, text) to anon, authenticated;

drop function if exists public.admin_department_position_catalog();

create or replace function public.admin_department_position_catalog()
returns table (
  department_id uuid,
  department_name text,
  position_id uuid,
  position_name text,
  authority_level int,
  employee_count bigint
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Admin access is required.';
  end if;

  return query
  select
    d.id,
    d.name,
    p.id,
    p.name,
    coalesce(p.authority_level, 1) as authority_level,
    count(distinct ea.employee_id) as employee_count
  from public.departments d
  left join public.department_positions dp
    on dp.department_id = d.id
  left join public.positions p
    on p.id = dp.position_id
   and p.is_active = true
  left join public.employee_assignments ea
    on ea.department_id = d.id
   and ea.position_id = p.id
   and ea.effective_from <= current_date
   and (ea.effective_to is null or ea.effective_to >= current_date)
  where d.is_active = true
  group by d.id, d.name, p.id, p.name, p.authority_level
  order by d.name, coalesce(p.authority_level, 1), p.name;
end;
$$;

grant execute on function public.admin_department_position_catalog() to authenticated;

notify pgrst, 'reload schema';
