-- Diskon Order manual dengan PIN manager (spesifikasi pos-januari: "void/refund/diskon manual dengan PIN manager").
-- Kolom jenis dan nilai diskon sudah ada sejak 0003; di sini ditambah alasan dan siapa yang menyetujui,
-- lalu server menolak Order berdiskon tanpa persetujuan owner/manager Cabang itu.
-- Persetujuan diberikan di perangkat secara offline (PIN dicek dari hash yang tersinkron), sama seperti void.

alter table public.orders
  add column discount_reason      text,
  add column discount_approved_by uuid references auth.users(id);

-- NOT VALID: hanya berlaku untuk baris baru/diubah, supaya migrasi tidak gagal karena data uji lama
-- yang diisi manual. Aplikasi sebelum fitur ini tidak pernah mengirim diskon.
alter table public.orders add constraint order_discount_fields check (
  (order_discount_type is null) = (order_discount_value is null)
  and (order_discount = 0
       or (order_discount_type is not null
           and discount_approved_by is not null
           and length(trim(coalesce(discount_reason, ''))) > 0))
) not valid;

create or replace function app.guard_order_discount() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.order_discount > 0
     and (tg_op = 'INSERT'
          or (new.order_discount, new.discount_approved_by) is distinct from (old.order_discount, old.discount_approved_by))
     and not app.user_has_outlet_role(new.discount_approved_by, new.tenant_id, new.outlet_id,
                                      array['owner','manager']::public.member_role[]) then
    raise exception 'discount_requires_manager' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_order_discount before insert or update on public.orders
  for each row execute function app.guard_order_discount();
