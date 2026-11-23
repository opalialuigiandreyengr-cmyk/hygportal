-- Migration 0232: Sync claimed awarded_badges to user_hyg_point_transactions.status = 'claimed'
-- Without double-adding points to user_hyg_point_accounts.balance.

create or replace function public.sync_awarded_badge_claim_to_point_tx()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := to_jsonb(old);
  v_was_claimed boolean;
  v_is_claimed boolean;
begin
  v_was_claimed :=
    coalesce((v_old->>'is_claimed')::boolean, false)
    or coalesce((v_old->>'claimed')::boolean, false)
    or nullif(trim(coalesce(v_old->>'claimed_at', '')), '') is not null
    or lower(trim(coalesce(v_old->>'status', ''))) = 'claimed';

  v_is_claimed :=
    coalesce((v_new->>'is_claimed')::boolean, false)
    or coalesce((v_new->>'claimed')::boolean, false)
    or nullif(trim(coalesce(v_new->>'claimed_at', '')), '') is not null
    or lower(trim(coalesce(v_new->>'status', ''))) = 'claimed';

  if v_is_claimed and not v_was_claimed then
    update public.user_hyg_point_transactions t
    set status = 'claimed',
        received_at = coalesce(t.received_at, now())
    where t.id = (
      select t2.id
      from public.user_hyg_point_transactions t2
      where t2.status = 'released'
        and t2.note = 'Badge Awarded: ' || new.badge_title
        and (
          t2.employee_id::text = new.employee_id
          or t2.user_profile_id::text = new.employee_id
          or t2.auth_user_id::text = new.employee_id
          or exists (
            select 1
            from public.user_profiles up
            where (up.id = t2.user_profile_id or up.auth_user_id = t2.auth_user_id)
              and up.employee_id::text = new.employee_id
          )
        )
      order by t2.created_at desc
      limit 1
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_sync_awarded_badge_claim_to_point_tx on public.awarded_badges;
create trigger trg_sync_awarded_badge_claim_to_point_tx
after update on public.awarded_badges
for each row
execute function public.sync_awarded_badge_claim_to_point_tx();

-- Backfill any already-claimed awarded_badges whose matching transaction is still 'released'
do $$
declare
  rec record;
  v_j jsonb;
  v_is_claimed boolean;
begin
  for rec in select * from public.awarded_badges loop
    v_j := to_jsonb(rec);
    v_is_claimed :=
      coalesce((v_j->>'is_claimed')::boolean, false)
      or coalesce((v_j->>'claimed')::boolean, false)
      or nullif(trim(coalesce(v_j->>'claimed_at', '')), '') is not null
      or lower(trim(coalesce(v_j->>'status', ''))) = 'claimed';

    if v_is_claimed then
      update public.user_hyg_point_transactions t
      set status = 'claimed',
          received_at = coalesce(t.received_at, now())
      where t.id = (
        select t2.id
        from public.user_hyg_point_transactions t2
        where t2.status = 'released'
          and t2.note = 'Badge Awarded: ' || rec.badge_title
          and (
            t2.employee_id::text = rec.employee_id
            or t2.user_profile_id::text = rec.employee_id
            or t2.auth_user_id::text = rec.employee_id
            or exists (
              select 1
              from public.user_profiles up
              where (up.id = t2.user_profile_id or up.auth_user_id = t2.auth_user_id)
                and up.employee_id::text = rec.employee_id
            )
          )
        order by t2.created_at desc
        limit 1
      );
    end if;
  end loop;
end;
$$;

-- RPC called by the HYG Portal mobile app when an employee taps "Claim" on BadgeAwardedModal.
-- Marks the matching 'released' badge point transaction as 'claimed' without double-adding points.
create or replace function public.claim_awarded_badge_transaction(p_awarded_badge_id text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_badge record;
begin
  select id, badge_title, employee_id
  into v_badge
  from public.awarded_badges
  where id = p_awarded_badge_id;

  if not found then
    return false;
  end if;

  update public.user_hyg_point_transactions t
  set status = 'claimed',
      received_at = coalesce(t.received_at, now())
  where t.id = (
    select t2.id
    from public.user_hyg_point_transactions t2
    where t2.status = 'released'
      and t2.note = 'Badge Awarded: ' || v_badge.badge_title
      and (
        t2.employee_id::text = v_badge.employee_id
        or t2.user_profile_id::text = v_badge.employee_id
        or t2.auth_user_id::text = v_badge.employee_id
        or exists (
          select 1
          from public.user_profiles up
          where (up.id = t2.user_profile_id or up.auth_user_id = t2.auth_user_id)
            and up.employee_id::text = v_badge.employee_id
        )
      )
    order by t2.created_at desc
    limit 1
  );

  return found;
end;
$$;

grant execute on function public.claim_awarded_badge_transaction(text) to authenticated;
grant execute on function public.claim_awarded_badge_transaction(text) to anon;
grant execute on function public.claim_awarded_badge_transaction(text) to service_role;
