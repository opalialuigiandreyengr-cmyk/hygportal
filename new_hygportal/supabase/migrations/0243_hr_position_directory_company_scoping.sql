-- Migration 0243: Scope hr_position_directory employee_count by HR/Admin assigned companies
-- Ensures the Positions screen under Master Data counts only employees belonging to
-- the logged-in HR (or Admin) user's assigned companies in hr_company_assignments.

drop function if exists public.hr_position_directory(text, text);

create or replace function public.hr_position_directory(
  p_username text default null,
  p_password text default null
)
returns table (
  position_id uuid,
  position_name text,
  authority_level int,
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
    and up.is_active = true
  limit 1;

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
    p.id as position_id,
    p.name as position_name,
    p.authority_level,
    count(distinct ea.employee_id) filter (
      where ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
        and (
          v_user_role is null
          or lower(trim(v_user_role)) not in ('hr', 'admin')
          or not exists (
            select 1
            from public.hr_company_assignments hca
            where hca.user_profile_id = v_user_profile_id
          )
          or ea.company_id in (
            select hca.company_id
            from public.hr_company_assignments hca
            where hca.user_profile_id = v_user_profile_id
          )
          or s.company_id in (
            select hca.company_id
            from public.hr_company_assignments hca
            where hca.user_profile_id = v_user_profile_id
          )
        )
    ) as employee_count,
    p.created_at,
    p.created_at as updated_at,
    p.is_active
  from public.positions p
  left join public.employee_assignments ea
    on ea.position_id = p.id
  left join public.stores s
    on s.id = ea.store_id
  where p.is_active = true
  group by p.id, p.name, p.authority_level, p.created_at, p.is_active
  order by p.name;
end;
$$;

grant execute on function public.hr_position_directory(text, text) to anon, authenticated;

notify pgrst, 'reload schema';
