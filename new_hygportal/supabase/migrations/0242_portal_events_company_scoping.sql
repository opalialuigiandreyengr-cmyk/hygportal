-- Migration 0242: Company scoping for portal_events (Events & Activities)
-- Super Admin can target specific companies or leave empty for All Companies.
-- HR users (e.g. seven11_hr / DU99, chits_hr / CHITS, hyg_hr / Goldilocks) can only
-- view and create events for their assigned companies in hr_company_assignments,
-- and employees only see global events or events tagged to their company.

-- 1. Add company_ids column + GIN index
alter table public.portal_events
  add column if not exists company_ids uuid[] not null default '{}'::uuid[];

create index if not exists idx_portal_events_company_ids
  on public.portal_events using gin (company_ids);

-- 2. Visibility helper for RLS and get_portal_events
create or replace function public.can_view_portal_event(p_company_ids uuid[])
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
  v_hr_company_ids uuid[];
  v_emp_id uuid;
  v_emp_company_ids uuid[];
begin
  -- Global event (empty company_ids) is visible to everyone
  if p_company_ids is null or cardinality(p_company_ids) = 0 then
    return true;
  end if;

  if v_uid is null then
    return false;
  end if;

  select up.id, lower(trim(coalesce(up.app_role, ''))), up.employee_id
  into v_profile_id, v_role, v_emp_id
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

    return p_company_ids && v_hr_company_ids;
  end if;

  if v_emp_id is not null then
    select array_agg(distinct cid)
    into v_emp_company_ids
    from (
      select coalesce(ea.company_id, s.company_id) as cid
      from public.employee_assignments ea
      left join public.stores s on s.id = ea.store_id
      where ea.employee_id = v_emp_id
        and ea.effective_from <= current_date
        and (ea.effective_to is null or ea.effective_to >= current_date)
    ) sub
    where cid is not null;

    if v_emp_company_ids is not null and cardinality(v_emp_company_ids) > 0 then
      return p_company_ids && v_emp_company_ids;
    end if;
  end if;

  return false;
end;
$$;

grant execute on function public.can_view_portal_event(uuid[]) to authenticated, anon, service_role;

-- 3. Update RLS policies on portal_events
drop policy if exists "Allow read access to portal_events" on public.portal_events;
create policy "Allow read access to portal_events"
  on public.portal_events for select
  to authenticated, anon
  using (public.can_view_portal_event(company_ids));

drop policy if exists "Allow authenticated update portal_events" on public.portal_events;
create policy "Allow authenticated update portal_events"
  on public.portal_events for update
  to authenticated
  using (public.can_view_portal_event(company_ids))
  with check (public.can_view_portal_event(company_ids));

drop policy if exists "Allow authenticated delete portal_events" on public.portal_events;
create policy "Allow authenticated delete portal_events"
  on public.portal_events for delete
  to authenticated
  using (public.can_view_portal_event(company_ids));

-- 4. Update get_portal_events RPC
drop function if exists public.get_portal_events(boolean);

create or replace function public.get_portal_events(p_only_active boolean default false)
returns table (
  id uuid,
  title text,
  type text,
  description text,
  location text,
  event_date date,
  end_date date,
  time_from text,
  time_to text,
  total_hours numeric,
  is_active boolean,
  created_by text,
  company_ids uuid[],
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select
    e.id,
    e.title,
    e.type,
    e.description,
    e.location,
    e.event_date,
    e.end_date,
    e.time_from,
    e.time_to,
    e.total_hours,
    e.is_active,
    e.created_by,
    coalesce(e.company_ids, '{}'::uuid[]) as company_ids,
    e.created_at,
    e.updated_at
  from public.portal_events e
  where (not p_only_active or e.is_active = true)
    and public.can_view_portal_event(e.company_ids)
  order by e.event_date desc, e.time_from asc;
end;
$$;

grant execute on function public.get_portal_events(boolean) to authenticated, anon, service_role;

-- 5. Update admin_save_portal_event RPC to accept & enforce p_company_ids
drop function if exists public.admin_save_portal_event(uuid, text, text, text, text, date, date, text, text, numeric, boolean, text);
drop function if exists public.admin_save_portal_event(uuid, text, text, text, text, date, date, text, text, numeric, boolean, text, uuid[]);

create or replace function public.admin_save_portal_event(
  p_id uuid default null,
  p_title text default '',
  p_type text default 'Event',
  p_description text default '',
  p_location text default '',
  p_event_date date default current_date,
  p_end_date date default null,
  p_time_from text default '08:00',
  p_time_to text default '17:00',
  p_total_hours numeric default 8.00,
  p_is_active boolean default true,
  p_created_by text default '',
  p_company_ids uuid[] default '{}'::uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_profile_id uuid;
  v_role text;
  v_hr_company_ids uuid[];
  v_effective_company_ids uuid[] := coalesce(p_company_ids, '{}'::uuid[]);
begin
  select up.id, lower(trim(coalesce(up.app_role, '')))
  into v_profile_id, v_role
  from public.user_profiles up
  where up.auth_user_id = auth.uid()
    and up.is_active = true
  limit 1;

  if v_role = 'hr' and v_profile_id is not null then
    select array_agg(hca.company_id)
    into v_hr_company_ids
    from public.hr_company_assignments hca
    where hca.user_profile_id = v_profile_id;

    if v_hr_company_ids is not null and cardinality(v_hr_company_ids) > 0 then
      -- Restrict HR to only their assigned companies
      if cardinality(v_effective_company_ids) = 0 then
        v_effective_company_ids := v_hr_company_ids;
      else
        select coalesce(array_agg(cid), '{}'::uuid[])
        into v_effective_company_ids
        from unnest(v_effective_company_ids) as cid
        where cid = any(v_hr_company_ids);

        if cardinality(v_effective_company_ids) = 0 then
          v_effective_company_ids := v_hr_company_ids;
        end if;
      end if;
    end if;
  end if;

  if p_id is not null and exists (select 1 from public.portal_events where id = p_id) then
    update public.portal_events
    set title = p_title,
        type = p_type,
        description = p_description,
        location = p_location,
        event_date = p_event_date,
        end_date = coalesce(p_end_date, p_event_date),
        time_from = p_time_from,
        time_to = p_time_to,
        total_hours = p_total_hours,
        is_active = p_is_active,
        company_ids = v_effective_company_ids,
        updated_at = now()
    where id = p_id
    returning id into v_id;
  else
    insert into public.portal_events (
      title, type, description, location, event_date, end_date,
      time_from, time_to, total_hours, is_active, created_by, company_ids
    )
    values (
      p_title, p_type, p_description, p_location, p_event_date,
      coalesce(p_end_date, p_event_date), p_time_from, p_time_to,
      p_total_hours, p_is_active, p_created_by, v_effective_company_ids
    )
    returning id into v_id;
  end if;

  return v_id;
end;
$$;

grant execute on function public.admin_save_portal_event(uuid, text, text, text, text, date, date, text, text, numeric, boolean, text, uuid[]) to authenticated, anon, service_role;

notify pgrst, 'reload schema';
