-- Migration 0244: Company scoping for rewards
-- 1. Adds company_ids uuid[] to public.rewards and backfills existing rewards to Goldilocks companies.
-- 2. Adds can_view_reward(uuid[]) so Super Admin sees all rewards while HR users
--    (e.g. hyg_hr, seven11_hr, chits_hr) only see rewards within their hr_company_assignments.
-- 3. Updates RLS policies and admin_get_rewards / admin_create_reward / admin_update_reward / admin_delete_reward.

-- 1. Add company_ids column + GIN index
alter table public.rewards
  add column if not exists company_ids uuid[] not null default '{}'::uuid[];

create index if not exists idx_rewards_company_ids
  on public.rewards using gin (company_ids);

-- 2. Backfill existing rewards (empty company_ids) to Goldilocks companies
--    so existing Goldilocks rewards stay visible to Super Admin and hyg_hr only.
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
    update public.rewards
    set company_ids = v_goldilocks_ids
    where company_ids is null
       or cardinality(company_ids) = 0;
  end if;
end;
$$;

-- 3. Visibility helper for RLS and admin_get_rewards
create or replace function public.can_view_reward(p_company_ids uuid[])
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

    -- Scoped HR/admin only sees rewards matching their assigned companies
    if p_company_ids is null or cardinality(p_company_ids) = 0 then
      return false;
    end if;

    return p_company_ids && v_hr_company_ids;
  end if;

  -- Regular employees: global (empty) or matching their active company assignment
  if p_company_ids is null or cardinality(p_company_ids) = 0 then
    return true;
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

grant execute on function public.can_view_reward(uuid[]) to authenticated, anon, service_role;

-- 4. Update RLS policies on public.rewards
drop policy if exists "Allow read access to authenticated users" on public.rewards;
create policy "Allow read access to authenticated users"
  on public.rewards for select
  to authenticated
  using (public.can_view_reward(company_ids));

drop policy if exists "Allow all access to admin users" on public.rewards;
create policy "Allow all access to admin users"
  on public.rewards for all
  to authenticated
  using (
    exists (
      select 1 from public.user_profiles up
      where up.auth_user_id = auth.uid()
        and up.is_active = true
        and up.app_role in ('admin', 'hr', 'super_admin')
    )
    and public.can_view_reward(company_ids)
  )
  with check (
    exists (
      select 1 from public.user_profiles up
      where up.auth_user_id = auth.uid()
        and up.is_active = true
        and up.app_role in ('admin', 'hr', 'super_admin')
    )
  );

-- 5. Update admin_get_rewards RPC
drop function if exists public.admin_get_rewards();
create or replace function public.admin_get_rewards()
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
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
    r.id,
    r.product_name,
    r.stocks,
    r.points_value,
    r.status,
    r.image_url,
    coalesce(r.company_ids, '{}'::uuid[]) as company_ids,
    r.created_at,
    r.updated_at
  from public.rewards r
  where public.can_view_reward(r.company_ids)
  order by r.created_at desc;
end;
$$;

-- 6. Update admin_create_reward RPC
drop function if exists public.admin_create_reward(text, integer, integer, text);
drop function if exists public.admin_create_reward(text, integer, integer, text, text);
drop function if exists public.admin_create_reward(text, integer, integer, text, text, uuid[]);
create or replace function public.admin_create_reward(
  p_product_name text,
  p_stocks integer,
  p_points_value integer,
  p_status text default 'Active',
  p_image_url text default null,
  p_company_ids uuid[] default '{}'::uuid[]
)
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
  company_ids uuid[],
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new_id uuid;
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

  insert into public.rewards (product_name, stocks, points_value, status, image_url, company_ids)
  values (
    trim(p_product_name),
    greatest(0, p_stocks),
    greatest(0, p_points_value),
    coalesce(p_status, 'Active'),
    nullif(trim(coalesce(p_image_url, '')), ''),
    v_effective_company_ids
  )
  returning public.rewards.id into v_new_id;

  return query
  select
    r.id,
    r.product_name,
    r.stocks,
    r.points_value,
    r.status,
    r.image_url,
    coalesce(r.company_ids, '{}'::uuid[]) as company_ids,
    r.created_at,
    r.updated_at
  from public.rewards r
  where r.id = v_new_id;
end;
$$;

-- 7. Update admin_update_reward RPC
drop function if exists public.admin_update_reward(uuid, text, integer, integer, text);
drop function if exists public.admin_update_reward(uuid, text, integer, integer, text, text);
drop function if exists public.admin_update_reward(uuid, text, integer, integer, text, text, uuid[]);
create or replace function public.admin_update_reward(
  p_reward_id uuid,
  p_product_name text,
  p_stocks integer,
  p_points_value integer,
  p_status text default 'Active',
  p_image_url text default null,
  p_company_ids uuid[] default null
)
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
  company_ids uuid[],
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile_id uuid;
  v_role text;
  v_hr_company_ids uuid[];
  v_effective_company_ids uuid[] := p_company_ids;
begin
  select up.id, lower(trim(coalesce(up.app_role, '')))
  into v_profile_id, v_role
  from public.user_profiles up
  where up.auth_user_id = auth.uid()
    and up.is_active = true
  limit 1;

  if v_effective_company_ids is not null and v_role = 'hr' and v_profile_id is not null then
    select array_agg(hca.company_id)
    into v_hr_company_ids
    from public.hr_company_assignments hca
    where hca.user_profile_id = v_profile_id;

    if v_hr_company_ids is not null and cardinality(v_hr_company_ids) > 0 then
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

  update public.rewards
  set product_name = trim(p_product_name),
      stocks = greatest(0, p_stocks),
      points_value = greatest(0, p_points_value),
      status = coalesce(p_status, 'Active'),
      image_url = nullif(trim(coalesce(p_image_url, '')), ''),
      company_ids = coalesce(v_effective_company_ids, company_ids),
      updated_at = now()
  where public.rewards.id = p_reward_id
    and public.can_view_reward(public.rewards.company_ids);

  return query
  select
    r.id,
    r.product_name,
    r.stocks,
    r.points_value,
    r.status,
    r.image_url,
    coalesce(r.company_ids, '{}'::uuid[]) as company_ids,
    r.created_at,
    r.updated_at
  from public.rewards r
  where r.id = p_reward_id;
end;
$$;

-- 8. Scope admin_delete_reward as well
create or replace function public.admin_delete_reward(p_reward_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.rewards
  where id = p_reward_id
    and public.can_view_reward(company_ids);
  return found;
end;
$$;

grant execute on function public.admin_get_rewards() to anon, authenticated, service_role;
grant execute on function public.admin_create_reward(text, integer, integer, text, text, uuid[]) to anon, authenticated, service_role;
grant execute on function public.admin_update_reward(uuid, text, integer, integer, text, text, uuid[]) to anon, authenticated, service_role;
grant execute on function public.admin_delete_reward(uuid) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
