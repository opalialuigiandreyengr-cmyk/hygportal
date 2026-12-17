-- Migration 0239: Independent per-company department approval ladders (e.g. DU99 vs Goldilocks)
-- Keeps public.department_approval_ladders and public.approval_level_routes untouched for Goldilocks,
-- while allowing DU99 (or any specific company_id) to configure its own route levels & positions.

-- 1. Per-company approval ladder tables
create table if not exists public.company_department_approval_ladders (
  company_id uuid not null references public.companies(id) on delete cascade,
  department_id uuid not null references public.departments(id) on delete cascade,
  authority_level int not null check (authority_level between 1 and 8),
  approver_position_id uuid references public.positions(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (company_id, department_id, authority_level)
);

alter table public.company_department_approval_ladders enable row level security;

drop policy if exists "Authenticated users can read company department approval ladders"
  on public.company_department_approval_ladders;
create policy "Authenticated users can read company department approval ladders"
  on public.company_department_approval_ladders for select
  to authenticated
  using (true);

create table if not exists public.company_approval_level_routes (
  company_id uuid not null references public.companies(id) on delete cascade,
  department_id uuid not null references public.departments(id) on delete cascade,
  requester_level int not null check (requester_level between 1 and 8),
  step_order int not null check (step_order between 1 and 2),
  approver_level int not null check (approver_level between 2 and 8),
  approver_position_id uuid references public.positions(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (company_id, department_id, requester_level, step_order)
);

alter table public.company_approval_level_routes enable row level security;

drop policy if exists "Authenticated users can read company approval level routes"
  on public.company_approval_level_routes;
create policy "Authenticated users can read company approval level routes"
  on public.company_approval_level_routes for select
  to authenticated
  using (true);

-- 2. Update hr_admin_department_approval_ladders to accept optional p_company_id
drop function if exists public.hr_admin_department_approval_ladders(text, text);
drop function if exists public.hr_admin_department_approval_ladders(text, text, uuid);

create or replace function public.hr_admin_department_approval_ladders(
  p_username text default null,
  p_password text default null,
  p_company_id uuid default null
)
returns table (
  department_id uuid,
  department_name text,
  route_levels int[],
  route_roles jsonb
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.hr_admin_has_access(p_username, p_password) then
    raise exception 'Admin access is required.';
  end if;

  if p_company_id is null then
    return query
    select
      d.id,
      d.name,
      coalesce(
        array_agg(l.authority_level order by l.authority_level)
          filter (where l.authority_level > 1),
        '{}'::int[]
      ) as route_levels,
      coalesce(
        jsonb_object_agg(
          l.authority_level::text,
          jsonb_build_object(
            'position_id', p.id,
            'position_name', p.name
          )
        ) filter (where l.authority_level > 1 and p.id is not null),
        '{}'::jsonb
      ) as route_roles
    from public.departments d
    left join public.department_approval_ladders l on l.department_id = d.id
    left join public.positions p on p.id = l.approver_position_id
    where d.is_active = true
    group by d.id, d.name
    order by d.name;
    return;
  end if;

  return query
  select
    d.id,
    d.name,
    coalesce(
      array_agg(l.authority_level order by l.authority_level)
        filter (where l.authority_level > 1),
      '{}'::int[]
    ) as route_levels,
    coalesce(
      jsonb_object_agg(
        l.authority_level::text,
        jsonb_build_object(
          'position_id', p.id,
          'position_name', p.name
        )
      ) filter (where l.authority_level > 1 and p.id is not null),
      '{}'::jsonb
    ) as route_roles
  from public.departments d
  left join public.company_department_approval_ladders l
    on l.department_id = d.id
   and l.company_id = p_company_id
  left join public.positions p on p.id = l.approver_position_id
  where d.is_active = true
  group by d.id, d.name
  order by d.name;
end;
$$;

grant execute on function public.hr_admin_department_approval_ladders(text, text, uuid) to anon, authenticated;

-- 3. Update hr_admin_set_department_approval_ladder to accept optional p_company_id
drop function if exists public.hr_admin_set_department_approval_ladder(text, text, uuid, int[], jsonb);
drop function if exists public.hr_admin_set_department_approval_ladder(text, text, uuid, int[], jsonb, uuid);
drop function if exists public.hr_admin_set_department_approval_ladder(text, text, uuid, int[]);

create or replace function public.hr_admin_set_department_approval_ladder(
  p_username text,
  p_password text,
  p_department_id uuid,
  p_levels int[],
  p_roles jsonb default '{}'::jsonb,
  p_company_id uuid default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_level int;
  v_role_id uuid;
  v_requester_level int;
  v_step_one_level int;
  v_step_two_level int;
  v_step_one_position_id uuid;
  v_step_two_position_id uuid;
begin
  if not public.hr_admin_has_access(p_username, p_password) then
    raise exception 'Admin access is required.';
  end if;

  if p_department_id is null then
    raise exception 'Department is required.';
  end if;

  if p_company_id is null then
    -- Default / Goldilocks path (unchanged)
    delete from public.department_approval_ladders
    where department_id = p_department_id;

    for v_level in
      select distinct level_value
      from unnest(coalesce(p_levels, '{}'::int[])) as level_value
      where level_value between 2 and 8
      order by level_value
    loop
      v_role_id := nullif(p_roles ->> v_level::text, '')::uuid;

      if v_role_id is not null and not exists (
        select 1
        from public.positions p
        join public.department_positions dp on dp.position_id = p.id
        where p.id = v_role_id
          and p.is_active = true
          and p.authority_level = v_level
          and dp.department_id = p_department_id
      ) then
        raise exception 'Selected role must be active, assigned to this department, and assigned to Level %.', v_level;
      end if;

      insert into public.department_approval_ladders (
        department_id,
        authority_level,
        approver_position_id
      )
      values (p_department_id, v_level, v_role_id)
      on conflict (department_id, authority_level) do update
      set approver_position_id = excluded.approver_position_id;
    end loop;

    delete from public.approval_level_routes
    where department_id = p_department_id;

    for v_requester_level in 1..8 loop
      select authority_level, approver_position_id
      into v_step_one_level, v_step_one_position_id
      from public.department_approval_ladders
      where department_id = p_department_id
        and authority_level > v_requester_level
      order by authority_level
      limit 1;

      select authority_level, approver_position_id
      into v_step_two_level, v_step_two_position_id
      from public.department_approval_ladders
      where department_id = p_department_id
        and authority_level > coalesce(v_step_one_level, v_requester_level)
      order by authority_level
      limit 1;

      if v_step_two_level is null and v_step_one_level is not null and v_step_one_level < 8 then
        select authority_level, approver_position_id
        into v_step_two_level, v_step_two_position_id
        from public.department_approval_ladders
        where authority_level = 8 and approver_position_id is not null
        limit 1;

        if v_step_two_level is null then
          v_step_two_level := 8;
          select p.id into v_step_two_position_id
          from public.positions p
          where p.authority_level = 8 and p.is_active = true
          limit 1;
        end if;
      end if;

      if v_step_one_level is not null then
        insert into public.approval_level_routes (
          department_id, requester_level, step_order, approver_level, approver_position_id
        )
        values (
          p_department_id, v_requester_level, 1, v_step_one_level, v_step_one_position_id
        );
      end if;

      if v_step_two_level is not null then
        insert into public.approval_level_routes (
          department_id, requester_level, step_order, approver_level, approver_position_id
        )
        values (
          p_department_id, v_requester_level, 2, v_step_two_level, v_step_two_position_id
        );
      end if;
    end loop;

    insert into public.audit_logs (action, entity_type, entity_id, metadata)
    values (
      'hr_admin_set_department_approval_ladder',
      'department',
      p_department_id,
      jsonb_build_object('levels', p_levels, 'roles', p_roles)
    );

    return 'Department approval ladder updated successfully.';
  end if;

  -- Company-specific path (e.g. DU99) — does not touch public.department_approval_ladders
  delete from public.company_department_approval_ladders
  where company_id = p_company_id
    and department_id = p_department_id;

  for v_level in
    select distinct level_value
    from unnest(coalesce(p_levels, '{}'::int[])) as level_value
    where level_value between 2 and 8
    order by level_value
  loop
    v_role_id := nullif(p_roles ->> v_level::text, '')::uuid;

    if v_role_id is not null and not exists (
      select 1
      from public.positions p
      join public.department_positions dp on dp.position_id = p.id
      where p.id = v_role_id
        and p.is_active = true
        and p.authority_level = v_level
        and dp.department_id = p_department_id
    ) then
      raise exception 'Selected role must be active, assigned to this department, and assigned to Level %.', v_level;
    end if;

    insert into public.company_department_approval_ladders (
      company_id,
      department_id,
      authority_level,
      approver_position_id
    )
    values (p_company_id, p_department_id, v_level, v_role_id)
    on conflict (company_id, department_id, authority_level) do update
    set approver_position_id = excluded.approver_position_id;
  end loop;

  delete from public.company_approval_level_routes
  where company_id = p_company_id
    and department_id = p_department_id;

  for v_requester_level in 1..8 loop
    select authority_level, approver_position_id
    into v_step_one_level, v_step_one_position_id
    from public.company_department_approval_ladders
    where company_id = p_company_id
      and department_id = p_department_id
      and authority_level > v_requester_level
    order by authority_level
    limit 1;

    select authority_level, approver_position_id
    into v_step_two_level, v_step_two_position_id
    from public.company_department_approval_ladders
    where company_id = p_company_id
      and department_id = p_department_id
      and authority_level > coalesce(v_step_one_level, v_requester_level)
    order by authority_level
    limit 1;

    if v_step_two_level is null and v_step_one_level is not null and v_step_one_level < 8 then
      select authority_level, approver_position_id
      into v_step_two_level, v_step_two_position_id
      from public.company_department_approval_ladders
      where company_id = p_company_id
        and authority_level = 8
        and approver_position_id is not null
      limit 1;

      if v_step_two_level is null then
        v_step_two_level := 8;
        select p.id into v_step_two_position_id
        from public.positions p
        where p.authority_level = 8 and p.is_active = true
        limit 1;
      end if;
    end if;

    if v_step_one_level is not null then
      insert into public.company_approval_level_routes (
        company_id, department_id, requester_level, step_order, approver_level, approver_position_id
      )
      values (
        p_company_id, p_department_id, v_requester_level, 1, v_step_one_level, v_step_one_position_id
      );
    end if;

    if v_step_two_level is not null then
      insert into public.company_approval_level_routes (
        company_id, department_id, requester_level, step_order, approver_level, approver_position_id
      )
      values (
        p_company_id, p_department_id, v_requester_level, 2, v_step_two_level, v_step_two_position_id
      );
    end if;
  end loop;

  insert into public.audit_logs (action, entity_type, entity_id, metadata)
  values (
    'hr_admin_set_department_approval_ladder',
    'department',
    p_department_id,
    jsonb_build_object('company_id', p_company_id, 'levels', p_levels, 'roles', p_roles)
  );

  return 'Company department approval ladder updated successfully.';
end;
$$;

grant execute on function public.hr_admin_set_department_approval_ladder(text, text, uuid, int[], jsonb, uuid) to anon, authenticated;

-- 4. Update hr_admin_store_route_scopes to read company_department_approval_ladders when present
drop function if exists public.hr_admin_store_route_scopes(text, text);
drop function if exists public.hr_admin_store_route_scopes();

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
      s.company_id,
      coalesce(s.area_id, cl.area_id) as area_id,
      coalesce(a.name, cluster_area.name, 'N/A') as area_name,
      s.cluster_id,
      coalesce(cl.name, 'N/A') as cluster_name
    from public.departments d
    cross join public.stores s
    left join public.companies comp on comp.id = s.company_id
    left join public.clusters cl on cl.id = s.cluster_id
    left join public.areas a on a.id = s.area_id
    left join public.areas cluster_area on cluster_area.id = cl.area_id
    where d.is_active = true
      and s.is_active = true
      and (
        (
          (
            lower(coalesce(comp.name, '')) like '%du99%'
            or lower(coalesce(comp.name, '')) like '%7-eleven%'
            or lower(coalesce(comp.name, '')) like '%7 eleven%'
            or lower(coalesce(comp.name, '')) like '%chatime%'
            or lower(coalesce(comp.name, '')) like '%icebergs%'
            or lower(coalesce(comp.name, '')) like '%taters%'
            or lower(coalesce(comp.name, '')) like '%savore%'
            or exists (
              select 1 from public.company_department_approval_ladders cdal
              where cdal.company_id = s.company_id
                and cdal.department_id = d.id
            )
          )
          and exists (
            select 1 from public.company_department_approval_ladders cdal
            where cdal.company_id = s.company_id
              and cdal.department_id = d.id
              and cdal.authority_level > 1
          )
        )
        or (
          not (
            lower(coalesce(comp.name, '')) like '%du99%'
            or lower(coalesce(comp.name, '')) like '%7-eleven%'
            or lower(coalesce(comp.name, '')) like '%7 eleven%'
            or lower(coalesce(comp.name, '')) like '%chatime%'
            or lower(coalesce(comp.name, '')) like '%icebergs%'
            or lower(coalesce(comp.name, '')) like '%taters%'
            or lower(coalesce(comp.name, '')) like '%savore%'
            or exists (
              select 1 from public.company_department_approval_ladders cdal
              where cdal.company_id = s.company_id
                and cdal.department_id = d.id
            )
          )
          and exists (
            select 1 from public.department_approval_ladders dal
            where dal.department_id = d.id
              and dal.authority_level = 2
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
                join lateral (
                  select *
                  from public.employee_assignments employee_scope
                  where employee_scope.employee_id = e.id
                    and employee_scope.is_primary = true
                    and employee_scope.effective_to is null
                  order by employee_scope.created_at desc
                  limit 1
                ) ea on true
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
                      and scope.cluster_id is not null
                      and coalesce(ea.cluster_id, employee_store.cluster_id, aa.cluster_id) = scope.cluster_id
                    )
                    or (
                      l.authority_level = 5
                      and scope.area_id is not null
                      and (
                        scope.company_id is null
                        or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                      )
                      and coalesce(ea.area_id, employee_store.area_id, employee_cluster.area_id, aa.area_id) = scope.area_id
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
                join lateral (
                  select *
                  from public.employee_assignments employee_scope
                  where employee_scope.employee_id = e.id
                    and employee_scope.is_primary = true
                    and employee_scope.effective_to is null
                  order by employee_scope.created_at desc
                  limit 1
                ) ea on true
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
              or lower(coalesce(comp.name, '')) like '%7 eleven%'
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

notify pgrst, 'reload schema';
