-- Migration 0233: Allow deleting point transactions from Points Management (anon + authenticated)

grant delete on public.user_hyg_point_transactions to anon, authenticated, service_role;

drop policy if exists "Admins can delete HYG point transactions" on public.user_hyg_point_transactions;
create policy "Admins can delete HYG point transactions"
on public.user_hyg_point_transactions for delete
to anon, authenticated
using (true);

create or replace function public.admin_delete_point_transaction(
  p_tx_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.user_hyg_point_transactions
  where id = p_tx_id;
  return found;
end;
$$;

grant execute on function public.admin_delete_point_transaction(uuid) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
