-- Migration 0231: Create public storage bucket and RLS policies for badge icons

insert into storage.buckets (id, name, public)
values ('badge-icons', 'badge-icons', true)
on conflict (id) do update
set public = true;

drop policy if exists "Anyone can read badge icons" on storage.objects;
drop policy if exists "Anon and authenticated can upload badge icons" on storage.objects;
drop policy if exists "Anon and authenticated can update badge icons" on storage.objects;
drop policy if exists "Anon and authenticated can delete badge icons" on storage.objects;

-- Allow reading badge icons publicly
create policy "Anyone can read badge icons"
on storage.objects for select
to public
using (bucket_id = 'badge-icons');

-- Allow uploading badge icons for anon and authenticated
create policy "Anon and authenticated can upload badge icons"
on storage.objects for insert
to anon, authenticated
with check (bucket_id = 'badge-icons');

-- Allow updating badge icons
create policy "Anon and authenticated can update badge icons"
on storage.objects for update
to anon, authenticated
using (bucket_id = 'badge-icons')
with check (bucket_id = 'badge-icons');

-- Allow deleting badge icons
create policy "Anon and authenticated can delete badge icons"
on storage.objects for delete
to anon, authenticated
using (bucket_id = 'badge-icons');
