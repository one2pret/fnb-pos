-- 20261224000001_shift_overview.sql
-- Ringkasan shift per Cabang untuk owner/manager. Dijumlahkan di database supaya tidak terpotong
-- batas baris API. security invoker: RLS pemanggil tetap berlaku. Order yang di-void tidak dihitung.
create or replace function public.shift_overview(p_outlet uuid, p_limit int default 50)
returns table (
  shift_id uuid, status text, cashier_name text, device_name text,
  opened_at timestamptz, closed_at timestamptz,
  opening_cash bigint, cash_sales bigint, qris_sales bigint,
  qris_pending_count bigint, qris_pending_amount bigint,
  order_count bigint, void_count bigint,
  expected_cash bigint, counted_cash bigint, cash_difference bigint, close_note text)
language sql stable security invoker set search_path = '' as $$
  select s.id, s.status, pr.full_name, d.name, s.opened_at, s.closed_at, s.opening_cash,
         coalesce(pay.cash, 0)::bigint, coalesce(pay.qris, 0)::bigint,
         coalesce(pay.pending_n, 0)::bigint, coalesce(pay.pending_amt, 0)::bigint,
         coalesce(ord.n, 0)::bigint, coalesce(ord.voided, 0)::bigint,
         s.expected_cash, s.counted_cash, s.cash_difference, s.close_note
    from public.shifts s
    left join public.devices d on d.id = s.device_id
    left join public.profiles pr on pr.user_id = s.cashier_id
    left join lateral (
      select sum(p.amount) filter (where p.method = 'cash' and p.status = 'succeeded') as cash,
             sum(p.amount) filter (where p.method <> 'cash' and p.status in ('succeeded', 'needs_verification')) as qris,
             count(*) filter (where p.status = 'needs_verification') as pending_n,
             sum(p.amount) filter (where p.status = 'needs_verification') as pending_amt
        from public.payments p
       where p.shift_id = s.id
         and not exists (select 1 from public.order_voids v where v.order_id = p.order_id)
    ) pay on true
    left join lateral (
      select count(*) filter (where v.id is null) as n, count(v.id) as voided
        from public.orders o left join public.order_voids v on v.order_id = o.id
       where o.shift_id = s.id and o.status = 'paid'
    ) ord on true
   where s.outlet_id = p_outlet
   order by (s.status = 'open') desc, s.opened_at desc
   limit least(greatest(p_limit, 1), 200);
$$;
revoke execute on function public.shift_overview(uuid, int) from public, anon;
grant execute on function public.shift_overview(uuid, int) to authenticated;
