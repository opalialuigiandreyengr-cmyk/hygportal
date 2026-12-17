-- Migration 0246: Company scoping for Employee Badges / Awarded History / Badge Requisitions and Trainings
-- Note: public.badges (the badge catalog) is shared across all companies.
-- Employee-linked badge records (awarded_badges, badge_award_requisitions) and trainings
-- are scoped to each HR user's assigned companies in hr_company_assignments, while Super Admin sees all.

-- 1. Add company_ids to public.trainings
alter table public.trainings
  add column if not exists company_ids uuid[] not null default '{}'::uuid[];

create index if not exists idx_trainings_company_ids
  on public.trainings using gin (company_ids);

-- 2. Backfill existing trainings (empty company_ids) to Goldilocks companies
do $$
declare
  v_goldilocks_ids uuid[];
begin
  select array_agg(distinct c.id)
  into v_goldilocks_ids
  from public.companies c
  where lower(trim(c.name)) in (
    'hyg',
    'chawnah foods inc.',
    'cake haven inc.',
    'fresh berry foods corp.',
    'cakes and occasions corp.'
  )
  or lower(trim(c.name)) like '%goldilocks%'
  or lower(trim(c.name)) like '%hyg%';

  if v_goldilocks_ids is null or cardinality(v_goldilocks_ids) = 0 then
    select array_agg(distinct hca.company_id)
    into v_goldilocks_ids
    from public.hr_company_assignments hca
    join public.user_profiles up on up.id = hca.user_profile_id
    where lower(trim(coalesce(up.username, ''))) = 'hyg_hr';
  end if;

  if v_goldilocks_ids is not null and cardinality(v_goldilocks_ids) > 0 then
    update public.trainings
    set company_ids = v_goldilocks_ids
    where company_ids is null
       or cardinality(company_ids) = 0;
  end if;
end;
$$;

-- 3. Helper: visibility check for employee-linked text IDs (awarded_badges, badge_award_requisitions)
create or replace function public.can_view_employee_id_text(p_employee_id text)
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
  v_target_emp_id uuid;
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

    begin
      v_target_emp_id := nullif(trim(coalesce(p_employee_id, '')), '')::uuid;
    exception when others then
      return false;
    end;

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

  return v_caller_emp_id is not null
     and nullif(trim(coalesce(p_employee_id, '')), '') = v_caller_emp_id::text;
end;
$$;

grant execute on function public.can_view_employee_id_text(text) to authenticated, anon, service_role;

-- 4. Auto-tag company_ids on INSERT for HR users on public.trainings
create or replace function public.assign_hr_company_ids_on_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_profile_id uuid;
  v_role text;
  v_hr_company_ids uuid[];
begin
  if v_uid is null then
    return new;
  end if;

  select up.id, lower(trim(coalesce(up.app_role, '')))
  into v_profile_id, v_role
  from public.user_profiles up
  where up.auth_user_id = v_uid
    and up.is_active = true
  limit 1;

  if v_role = 'hr' and v_profile_id is not null then
    select array_agg(hca.company_id)
    into v_hr_company_ids
    from public.hr_company_assignments hca
    where hca.user_profile_id = v_profile_id;

    if v_hr_company_ids is not null and cardinality(v_hr_company_ids) > 0 then
      if new.company_ids is null or cardinality(new.company_ids) = 0 then
        new.company_ids := v_hr_company_ids;
      else
        select coalesce(array_agg(cid), '{}'::uuid[])
        into new.company_ids
        from unnest(new.company_ids) as cid
        where cid = any(v_hr_company_ids);

        if cardinality(new.company_ids) = 0 then
          new.company_ids := v_hr_company_ids;
        end if;
      end if;
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_badges_assign_hr_company_ids on public.badges;

drop trigger if exists trg_trainings_assign_hr_company_ids on public.trainings;
create trigger trg_trainings_assign_hr_company_ids
  before insert on public.trainings
  for each row
  execute function public.assign_hr_company_ids_on_insert();

-- 5. Ensure public.badges remains shared across all companies
drop policy if exists "Public select badges" on public.badges;
create policy "Public select badges"
  on public.badges for select
  using (true);

drop policy if exists "Public insert badges" on public.badges;
create policy "Public insert badges"
  on public.badges for insert
  with check (true);

drop policy if exists "Public update badges" on public.badges;
create policy "Public update badges"
  on public.badges for update
  using (true);

drop policy if exists "Public delete badges" on public.badges;
create policy "Public delete badges"
  on public.badges for delete
  using (true);

-- 6. Update RLS policies on public.awarded_badges
drop policy if exists "Public select awarded_badges" on public.awarded_badges;
create policy "Public select awarded_badges"
  on public.awarded_badges for select
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

drop policy if exists "Public update awarded_badges" on public.awarded_badges;
create policy "Public update awarded_badges"
  on public.awarded_badges for update
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

drop policy if exists "Public delete awarded_badges" on public.awarded_badges;
create policy "Public delete awarded_badges"
  on public.awarded_badges for delete
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

-- 7. Update RLS policies on public.badge_award_requisitions
drop policy if exists "Public select badge_award_requisitions" on public.badge_award_requisitions;
create policy "Public select badge_award_requisitions"
  on public.badge_award_requisitions for select
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

drop policy if exists "Public update badge_award_requisitions" on public.badge_award_requisitions;
create policy "Public update badge_award_requisitions"
  on public.badge_award_requisitions for update
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

drop policy if exists "Public delete badge_award_requisitions" on public.badge_award_requisitions;
create policy "Public delete badge_award_requisitions"
  on public.badge_award_requisitions for delete
  to authenticated
  using (public.can_view_employee_id_text(employee_id));

-- 8. Update RLS policies on public.trainings
drop policy if exists "Public select trainings" on public.trainings;
create policy "Public select trainings"
  on public.trainings for select
  to authenticated
  using (public.can_view_reward(company_ids));

drop policy if exists "Public insert trainings" on public.trainings;
create policy "Public insert trainings"
  on public.trainings for insert
  to authenticated
  with check (
    exists (
      select 1 from public.user_profiles up
      where up.auth_user_id = auth.uid()
        and up.is_active = true
        and up.app_role in ('admin', 'hr', 'super_admin')
    )
  );

drop policy if exists "Public update trainings" on public.trainings;
create policy "Public update trainings"
  on public.trainings for update
  to authenticated
  using (public.can_view_reward(company_ids))
  with check (public.can_view_reward(company_ids));

drop policy if exists "Public delete trainings" on public.trainings;
create policy "Public delete trainings"
  on public.trainings for delete
  to authenticated
  using (public.can_view_reward(company_ids));

notify pgrst, 'reload schema';
