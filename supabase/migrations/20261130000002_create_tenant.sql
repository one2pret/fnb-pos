-- 20261130000002_create_tenant.sql
-- Pendaftaran tenant (#4): satu panggilan membuat Tenant, Langganan trial, tenant_settings,
-- Cabang pertama, dan Keanggotaan owner. Semua atau tidak sama sekali (satu transaksi).
--
-- Dipanggil langsung dari aplikasi lewat Supabase RPC: supabase.rpc('create_tenant', {...}).
-- Tidak perlu Edge Function: fungsi ini security definer dan memakai auth.uid() dari JWT,
-- jadi klien tidak bisa mendaftarkan tenant atas nama orang lain.

create or replace function public.create_tenant(p_tenant_name text, p_outlet_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user   uuid := auth.uid();
  v_tenant uuid;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  insert into public.tenants (name) values (trim(p_tenant_name))
    returning id into v_tenant;

  -- Kuota trial (spec: 1 cabang, 3 user, 1 perangkat). Harus ada sebelum cabang dibuat,
  -- karena trigger kuota cabang membaca langganan ini.
  insert into public.subscriptions (tenant_id, status, plan_code, max_outlets, max_users, max_devices)
  values (v_tenant, 'trial', 'trial', 1, 3, 1);

  insert into public.tenant_settings (tenant_id) values (v_tenant);

  insert into public.outlets (tenant_id, name) values (v_tenant, trim(p_outlet_name));

  insert into public.memberships (tenant_id, user_id, outlet_id, role)
  values (v_tenant, v_user, null, 'owner');

  return v_tenant;
end $$;

revoke execute on function public.create_tenant(text, text) from public, anon;
grant execute on function public.create_tenant(text, text) to authenticated;
