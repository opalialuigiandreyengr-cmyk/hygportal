-- Migration 0245: Company scoping for reward_redemptions
-- Ensures HR users (e.g. seven11_hr / DU99, chits_hr / CHITS, hyg_hr / Goldilocks)
-- only view, approve/reject, and delete reward redemptions for employees in their
-- assigned companies in hr_company_assignments, while Super Admin sees all.

create or replace function public.can_view_reward_redemption(
  p_employee_id uuid,
  p_auth_user_id uuid,
  p_user_profile_id uuid,
  p_reward_id uuid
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
  v_reward_company_ids uuid[];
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

    -- Resolve target employee_id if only user_profile_id or auth_user_id was recorded
    if v_target_emp_id is null then
      select up2.employee_id
      into v_target_emp_id
      from public.user_profiles up2
      where (p_user_profile_id is not null and up2.id = p_user_profile_id)
         or (p_auth_user_id is not null and up2.auth_user_id = p_auth_user_id)
      limit 1;
    end if;

    if v_target_emp_id is not null then
      -- Active employee assignments first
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

      -- Fallback to any historical assignment if no active one exists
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
    end if;

    -- Fallback to linked reward's company_ids if employee has no company assignment
    if p_reward_id is not null then
      select r.company_ids
      into v_reward_company_ids
      from public.rewards r
      where r.id = p_reward_id;

      if v_reward_company_ids is not null and cardinality(v_reward_company_ids) > 0 then
        return v_reward_company_ids && v_hr_company_ids;
      end if;
    end if;

    return false;
  end if;

  -- Regular employees can view their own redemptions
  return (p_auth_user_id is not null and p_auth_user_id = v_uid)
      or (v_profile_id is not null and p_user_profile_id is not null and p_user_profile_id = v_profile_id)
      or (v_caller_emp_id is not null and p_employee_id is not null and p_employee_id = v_caller_emp_id);
end;
$$;

grant execute on function public.can_view_reward_redemption(uuid, uuid, uuid, uuid) to authenticated, anon, service_role;

-- Update RLS policies on public.reward_redemptions
drop policy if exists "Public select reward_redemptions" on public.reward_redemptions;
create policy "Public select reward_redemptions"
  on public.reward_redemptions for select
  to authenticated
  using (public.can_view_reward_redemption(employee_id, auth_user_id, user_profile_id, reward_id));

drop policy if exists "Public update reward_redemptions" on public.reward_redemptions;
create policy "Public update reward_redemptions"
  on public.reward_redemptions for update
  to authenticated
  using (public.can_view_reward_redemption(employee_id, auth_user_id, user_profile_id, reward_id));

drop policy if exists "Public delete reward_redemptions" on public.reward_redemptions;
create policy "Public delete reward_redemptions"
  on public.reward_redemptions for delete
  to authenticated
  using (public.can_view_reward_redemption(employee_id, auth_user_id, user_profile_id, reward_id));

-- Update admin_get_reward_redemptions RPC with company scoping
create or replace function public.admin_get_reward_redemptions()
returns table (
  id uuid,
  reward_id uuid,
  reward_name text,
  category text,
  image_url text,
  points_cost integer,
  status text,
  redeemed_at timestamptz,
  employee_id uuid,
  employee_name text,
  department text,
  notes text,
  reviewed_by text,
  reviewed_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select
    rr.id,
    rr.reward_id,
    coalesce(nullif(trim(rr.reward_name), ''), r.product_name, 'Reward')::text as reward_name,
    coalesce(nullif(trim(rr.category), ''), 'General')::text as category,
    coalesce(rr.image_url, r.image_url)::text as image_url,
    rr.points_cost,
    rr.status,
    rr.redeemed_at,
    rr.employee_id,
    coalesce(
      nullif(trim(rr.employee_name), ''),
      nullif(trim(concat_ws(' ', e.first_name, e.last_name)), ''),
      up.display_name,
      'Employee'
    )::text as employee_name,
    coalesce(
      nullif(trim(rr.department), ''),
      d.name,
      e.department,
      'General'
    )::text as department,
    coalesce(rr.notes, '')::text as notes,
    rr.reviewed_by,
    rr.reviewed_at
  from public.reward_redemptions rr
  left join public.rewards r on r.id = rr.reward_id
  left join public.employees e on e.id = rr.employee_id
  left join public.departments d on d.id = e.department_id
  left join public.user_profiles up on up.id = rr.user_profile_id
  where public.can_view_reward_redemption(rr.employee_id, rr.auth_user_id, rr.user_profile_id, rr.reward_id)
  order by rr.redeemed_at desc;
end;
$$;

-- Update admin_update_reward_redemption_status RPC with company scoping check
create or replace function public.admin_update_reward_redemption_status(
  p_redemption_id uuid,
  p_status text,
  p_notes text default null,
  p_reviewed_by text default 'Super Admin'
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_status text := lower(trim(coalesce(p_status, '')));
  v_red record;
  v_account_id uuid;
begin
  if v_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Invalid redemption status: %', p_status;
  end if;

  select *
  into v_red
  from public.reward_redemptions
  where id = p_redemption_id
  for update;

  if not found then
    return false;
  end if;

  if not public.can_view_reward_redemption(
    v_red.employee_id,
    v_red.auth_user_id,
    v_red.user_profile_id,
    v_red.reward_id
  ) then
    return false;
  end if;

  -- If rejecting a pending request, refund points and restore 1 stock
  if v_red.status = 'pending' and v_status = 'rejected' then
    if v_red.reward_id is not null then
      update public.rewards
      set stocks = stocks + 1,
          updated_at = now()
      where id = v_red.reward_id;
    end if;

    if coalesce(v_red.points_cost, 0) > 0 then
      select a.id
      into v_account_id
      from public.user_hyg_point_accounts a
      where (v_red.auth_user_id is not null and a.auth_user_id = v_red.auth_user_id)
         or (v_red.employee_id is not null and a.employee_id = v_red.employee_id)
         or (v_red.user_profile_id is not null and a.user_profile_id = v_red.user_profile_id)
      order by a.updated_at desc
      limit 1;

      if v_account_id is not null then
        update public.user_hyg_point_accounts
        set balance = balance + v_red.points_cost,
            updated_at = now()
        where id = v_account_id;

        insert into public.user_hyg_point_transactions (
          account_id,
          user_profile_id,
          auth_user_id,
          employee_id,
          source,
          points,
          status,
          received_at,
          note
        ) values (
          v_account_id,
          v_red.user_profile_id,
          v_red.auth_user_id,
          v_red.employee_id,
          'Redemption Refund',
          v_red.points_cost,
          'claimed',
          now(),
          'Refund for rejected redemption: ' || v_red.reward_name
        );
      end if;
    end if;
  end if;

  update public.reward_redemptions
  set status = v_status,
      notes = coalesce(nullif(trim(p_notes), ''), notes),
      reviewed_by = p_reviewed_by,
      reviewed_at = now(),
      updated_at = now()
  where id = p_redemption_id;

  return true;
end;
$$;

-- Update admin_delete_reward_redemption RPC with company scoping check
create or replace function public.admin_delete_reward_redemption(
  p_redemption_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.reward_redemptions
  where id = p_redemption_id
    and public.can_view_reward_redemption(employee_id, auth_user_id, user_profile_id, reward_id);
  return found;
end;
$$;

grant execute on function public.admin_get_reward_redemptions() to anon, authenticated, service_role;
grant execute on function public.admin_update_reward_redemption_status(uuid, text, text, text) to anon, authenticated, service_role;
grant execute on function public.admin_delete_reward_redemption(uuid) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
