-- 20261224000002_daily_sales.sql
-- Laporan penjualan satu Cabang untuk satu tanggal, menurut zona waktu Cabang.
-- security invoker: RLS pemanggil tetap berlaku. Order yang di-void tidak masuk penjualan,
-- tetapi jumlah dan nilainya dilaporkan terpisah.
create or replace function public.daily_sales(p_outlet uuid, p_day date)
returns jsonb
language sql stable security invoker set search_path = '' as $$
  with sold as (
    select o.*, exists (select 1 from public.order_voids v where v.order_id = o.id) as voided
      from public.orders o
      join public.outlets ot on ot.id = o.outlet_id
     where o.outlet_id = p_outlet and o.status = 'paid'
       and o.paid_at >= (p_day::timestamp at time zone ot.timezone)
       and o.paid_at < ((p_day + 1)::timestamp at time zone ot.timezone)
  ), valid as (select * from sold where not voided),
  pay as (
    select coalesce(sum(p.amount) filter (where p.method = 'cash' and p.status = 'succeeded'), 0) as cash,
           coalesce(sum(p.amount) filter (where p.method <> 'cash' and p.status in ('succeeded', 'needs_verification')), 0) as qris,
           coalesce(sum(p.amount) filter (where p.status = 'needs_verification'), 0) as qris_pending
      from public.payments p join valid on valid.id = p.order_id
  ), products as (
    select l.name, sum(l.qty) as qty, sum(l.gross - l.line_discount - l.order_discount_share) as amount
      from public.order_lines l join valid on valid.id = l.order_id
     group by l.product_id, l.name
  )
  select jsonb_build_object(
    'order_count', (select count(*) from valid),
    'subtotal', (select coalesce(sum(discounted_subtotal), 0) from valid),
    'service_charge', (select coalesce(sum(service_charge), 0) from valid),
    'tax', (select coalesce(sum(tax), 0) from valid),
    'rounding', (select coalesce(sum(rounding), 0) from valid),
    'grand_total', (select coalesce(sum(grand_total), 0) from valid),
    'cash', (select cash from pay),
    'qris', (select qris from pay),
    'qris_pending', (select qris_pending from pay),
    'void_count', (select count(*) from sold where voided),
    'void_total', (select coalesce(sum(grand_total), 0) from sold where voided),
    'products', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'qty', qty, 'amount', amount)
                                           order by qty desc, amount desc, name), '[]'::jsonb) from products));
$$;
revoke execute on function public.daily_sales(uuid, date) from public, anon;
grant execute on function public.daily_sales(uuid, date) to authenticated;
