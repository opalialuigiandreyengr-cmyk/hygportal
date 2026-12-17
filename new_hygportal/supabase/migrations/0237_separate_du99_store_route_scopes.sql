-- Migration 0237: Enforce company isolation on hr_admin_store_route_scopes
-- Prevents Goldilocks managers from appearing in DU99 store route maps (and vice versa)
-- when stores share an area_id or cluster_id.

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
    left join public.clusters cl on cl.id = s.cluster_id
    left join public.areas a on a.id = s.area_id
    left join public.areas cluster_area on cluster_area.id = cl.area_id
    where d.is_active = true
      and s.is_active = true
      and exists (
        select 1 from public.department_approval_ladders dal
        where dal.department_id = d.id
          and dal.authority_level = 2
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
                    scope.company_id is null
                    or coalesce(ea.company_id, employee_store.company_id, aa.company_id) = scope.company_id
                  )
                  and (
                    (
                      l.authority_level = 2 and (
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
                      and coalesce(ea.area_id, employee_store.area_id, employee_cluster.area_id, aa.area_id) = scope.area_id
                    )
                    or (
                      l.authority_level not in (2, 4, 5)
                      and coalesce(ea.company_id, aa.company_id) = scope.company_id
                    )
                  )
              ) named_approvers
            ),
            -- Level 2 Fallback: If no Store Manager is assigned to this store,
            -- reflect Assistant Store Manager(s) tagged with (ASM)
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
        from public.department_approval_ladders l
        where l.department_id = scope.department_id
          and l.authority_level > 1
      ) level_approvers
    ), '{}'::jsonb) as route_approvers
  from store_scopes scope
  order by scope.department_name, scope.store_name;
end;
$$;

grant execute on function public.hr_admin_store_route_scopes(text, text) to anon, authenticated;
