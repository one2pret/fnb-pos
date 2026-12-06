-- 20261205000001_device_accounts.sql (#7, ADR-0006)
-- Setiap perangkat terdaftar punya akun Supabase Auth sendiri. Identitas perangkat dibaca dari
-- tabel devices (bukan memberships). Kebijakan di bawah ADITIF: kebijakan owner/manager/kasir
-- yang sudah ada tidak diubah; PostgreSQL menggabungkan kebijakan permisif dengan OR.

-- ---------------------------------------------------------------------------
-- Kolom penghubung ke akun Auth perangkat
-- ---------------------------------------------------------------------------
alter table public.devices
  add column auth_user_id uuid unique references auth.users(id) on delete set null;

-- auth_user_id hanya boleh diisi server (Edge Function, service role). Kalau klien bisa menulisnya,
-- seorang manager bisa mengarahkan perangkat ke user mana pun dan memberinya akses perangkat.
-- Karena itu hak INSERT/UPDATE untuk klien dipersempit ke kolom per kolom.
revoke insert, update on public.devices from authenticated;
grant insert (id, tenant_id, outlet_id, name, mode, registered_by, code, is_active, revoked_at)
  on public.devices to authenticated;
grant update (name, mode, code, is_active, revoked_at)
  on public.devices to authenticated;
grant select, update on public.devices to service_role;

-- ---------------------------------------------------------------------------
-- Fungsi akses perangkat (security definer: membaca devices tanpa terhalang RLS-nya sendiri)
-- ---------------------------------------------------------------------------
-- Perangkat aktif milik akun yang sedang login; kosong bila akun bukan perangkat atau sudah dicabut.
create or replace function app.current_device()
returns table (device_id uuid, tenant_id uuid, outlet_id uuid)
language sql stable security definer set search_path = '' as $$
  select d.id, d.tenant_id, d.outlet_id
    from public.devices d
   where d.auth_user_id = auth.uid() and d.is_active;
$$;

create or replace function app.device_in_tenant(p_tenant uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from app.current_device() c where c.tenant_id = p_tenant);
$$;

create or replace function app.device_in_outlet(p_tenant uuid, p_outlet uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from app.current_device() c
                  where c.tenant_id = p_tenant and c.outlet_id = p_outlet);
$$;

grant execute on function app.current_device() to authenticated;
grant execute on function app.device_in_tenant(uuid) to authenticated;
grant execute on function app.device_in_outlet(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- BACA: menu tenant, data Cabang perangkat itu saja
-- ---------------------------------------------------------------------------
-- Menu tingkat tenant (harga dasar sama untuk semua Cabang; harga Cabang ada di outlet_prices).
do $$
declare t text;
begin
  foreach t in array array['brands','categories','products','product_variants','modifier_groups',
                           'modifiers','product_modifier_groups']
  loop
    execute format('create policy %1$s_device_select on public.%1$I for select to authenticated
                    using (app.device_in_tenant(tenant_id))', t);
  end loop;
end $$;

-- Data Cabang: harga, denah, transaksi.
do $$
declare t text;
begin
  foreach t in array array['outlet_prices','table_areas','dining_tables','shifts','cash_movements',
                           'orders','order_lines','order_line_modifiers','payments','order_voids']
  loop
    execute format('create policy %1$s_device_select on public.%1$I for select to authenticated
                    using (app.device_in_outlet(tenant_id, outlet_id))', t);
  end loop;
end $$;

-- Cabang sendiri, baris perangkat sendiri, pengaturan tenant (info struk, dsb.).
create policy outlets_device_select on public.outlets for select to authenticated
  using (app.device_in_outlet(tenant_id, id));
create policy devices_self_select on public.devices for select to authenticated
  using (auth_user_id = auth.uid());
create policy tenant_settings_device_select on public.tenant_settings for select to authenticated
  using (app.device_in_tenant(tenant_id));

-- Staf Cabang itu (kasir/manager/dapur) beserta pin_hash: untuk login PIN offline.
-- Owner tidak ikut (outlet_id null) — owner tidak login dengan PIN di tablet.
create policy memberships_device_select on public.memberships for select to authenticated
  using (outlet_id is not null and is_active and app.device_in_outlet(tenant_id, outlet_id));

-- Nama staf Cabang itu untuk layar pilih kasir.
create policy profiles_device_select on public.profiles for select to authenticated
  using (exists (select 1 from public.memberships m
                  where m.user_id = profiles.user_id and m.is_active and m.outlet_id is not null
                    and app.device_in_outlet(m.tenant_id, m.outlet_id)));

-- ---------------------------------------------------------------------------
-- TULIS: hak setara kasir untuk Cabang perangkat itu (tidak bisa mengubah menu/harga/pengaturan)
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['shifts','cash_movements','orders','order_lines','order_line_modifiers','order_voids']
  loop
    execute format('create policy %1$s_device_insert on public.%1$I for insert to authenticated
                    with check (app.device_in_outlet(tenant_id, outlet_id))', t);
  end loop;
  foreach t in array array['shifts','orders','order_lines','order_line_modifiers']
  loop
    execute format('create policy %1$s_device_update on public.%1$I for update to authenticated
                    using (app.device_in_outlet(tenant_id, outlet_id))
                    with check (app.device_in_outlet(tenant_id, outlet_id))', t);
  end loop;
  foreach t in array array['order_lines','order_line_modifiers']
  loop
    execute format('create policy %1$s_device_delete on public.%1$I for delete to authenticated
                    using (app.device_in_outlet(tenant_id, outlet_id))', t);
  end loop;
end $$;

-- Pembayaran: aturan sama dengan kasir (tunai lunas, QRIS statis menunggu verifikasi, QRIS dinamis
-- menunggu webhook; perangkat tidak pernah bisa menandai QRIS lunas sendiri).
create policy payments_device_insert on public.payments for insert to authenticated
  with check (
    app.device_in_outlet(tenant_id, outlet_id)
    and ((method = 'cash' and status = 'succeeded')
         or (method = 'qris_static' and status = 'needs_verification')
         or (method = 'qris_dynamic' and status = 'pending'))
    and verified_by is null);
