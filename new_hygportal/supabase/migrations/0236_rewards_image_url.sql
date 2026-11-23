-- Migration 0236: Add image_url to rewards + public 'reward-images' storage bucket

-- 1. Public storage bucket for reward product images
insert into storage.buckets (id, name, public)
values ('reward-images', 'reward-images', true)
on conflict (id) do update
set public = true;

drop policy if exists "Anyone can read reward images" on storage.objects;
drop policy if exists "Anon and authenticated can upload reward images" on storage.objects;
drop policy if exists "Anon and authenticated can update reward images" on storage.objects;
drop policy if exists "Anon and authenticated can delete reward images" on storage.objects;

create policy "Anyone can read reward images"
on storage.objects for select
to public
using (bucket_id = 'reward-images');

create policy "Anon and authenticated can upload reward images"
on storage.objects for insert
to anon, authenticated
with check (bucket_id = 'reward-images');

create policy "Anon and authenticated can update reward images"
on storage.objects for update
to anon, authenticated
using (bucket_id = 'reward-images')
with check (bucket_id = 'reward-images');

create policy "Anon and authenticated can delete reward images"
on storage.objects for delete
to anon, authenticated
using (bucket_id = 'reward-images');

-- 2. Add image_url column to public.rewards
alter table public.rewards add column if not exists image_url text;

-- 3. Refresh rewards RPCs to include image_url
drop function if exists public.admin_get_rewards();
create or replace function public.admin_get_rewards()
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select r.id, r.product_name, r.stocks, r.points_value, r.status, r.image_url, r.created_at, r.updated_at
  from public.rewards r
  order by r.created_at desc;
end;
$$;

drop function if exists public.admin_create_reward(text, integer, integer, text);
drop function if exists public.admin_create_reward(text, integer, integer, text, text);
create or replace function public.admin_create_reward(
  p_product_name text,
  p_stocks integer,
  p_points_value integer,
  p_status text default 'Active',
  p_image_url text default null
)
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new_id uuid;
begin
  insert into public.rewards (product_name, stocks, points_value, status, image_url)
  values (
    trim(p_product_name),
    greatest(0, p_stocks),
    greatest(0, p_points_value),
    coalesce(p_status, 'Active'),
    nullif(trim(coalesce(p_image_url, '')), '')
  )
  returning public.rewards.id into v_new_id;

  return query
  select r.id, r.product_name, r.stocks, r.points_value, r.status, r.image_url, r.created_at, r.updated_at
  from public.rewards r
  where r.id = v_new_id;
end;
$$;

drop function if exists public.admin_update_reward(uuid, text, integer, integer, text);
drop function if exists public.admin_update_reward(uuid, text, integer, integer, text, text);
create or replace function public.admin_update_reward(
  p_reward_id uuid,
  p_product_name text,
  p_stocks integer,
  p_points_value integer,
  p_status text default 'Active',
  p_image_url text default null
)
returns table (
  id uuid,
  product_name text,
  stocks integer,
  points_value integer,
  status text,
  image_url text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.rewards
  set product_name = trim(p_product_name),
      stocks = greatest(0, p_stocks),
      points_value = greatest(0, p_points_value),
      status = coalesce(p_status, 'Active'),
      image_url = nullif(trim(coalesce(p_image_url, '')), ''),
      updated_at = now()
  where public.rewards.id = p_reward_id;

  return query
  select r.id, r.product_name, r.stocks, r.points_value, r.status, r.image_url, r.created_at, r.updated_at
  from public.rewards r
  where r.id = p_reward_id;
end;
$$;

grant execute on function public.admin_get_rewards() to anon, authenticated, service_role;
grant execute on function public.admin_create_reward(text, integer, integer, text, text) to anon, authenticated, service_role;
grant execute on function public.admin_update_reward(uuid, text, integer, integer, text, text) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
