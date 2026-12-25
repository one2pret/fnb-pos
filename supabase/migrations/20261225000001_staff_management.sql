-- 20261225000001_staff_management.sql
-- Kelola staf dari aplikasi (owner/manager): tambah, ubah nama/peran, nonaktifkan/aktifkan lagi.
--
-- Penulisan keanggotaan tetap memakai kebijakan RLS yang sudah ada (memberships_write_owner /
-- memberships_write_manager) dan trigger kuota user. Migrasi ini hanya menambah:
--  1. app.can_manage_membership(): aturan "siapa boleh mengelola keanggotaan ini" dalam satu fungsi,
--     sama persis dengan kedua kebijakan tulis di atas.
--  2. Profil staf NONAKTIF tetap terbaca oleh pengelolanya (kebijakan lama hanya untuk anggota aktif),
--     supaya daftar staf bisa menampilkan nama orang yang sudah dinonaktifkan.
--  3. public.set_staff_name(): mengganti nama staf. Profil berlaku lintas tenant, jadi pengelola
--     hanya boleh mengganti nama orang yang tidak tergabung di tenant lain.
--  4. Staf yang masih memegang shift terbuka tidak bisa dinonaktifkan atau dipindah ke peran yang
--     tidak bisa menutup shift (shift itu tidak akan bisa ditutup).

-- ---------------------------------------------------------------------------
-- 1. Siapa boleh mengelola satu keanggotaan
-- ---------------------------------------------------------------------------
create or replace function app.can_manage_membership(p_tenant uuid, p_outlet uuid, p_role public.member_role)
returns boolean
language sql stable security definer set search_path = '' as $$
  select app.has_tenant_role(p_tenant, array['owner']::public.member_role[])
      or (p_outlet is not null and p_role in ('cashier', 'kitchen')
          and app.has_outlet_role(p_tenant, p_outlet, array['manager']::public.member_role[]));
$$;

-- ---------------------------------------------------------------------------
-- 2. Profil staf (aktif maupun nonaktif) terbaca oleh pengelola yang boleh melihat keanggotaannya
-- ---------------------------------------------------------------------------
create or replace function app.can_see_staff_profile(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.user_id = p_user
      and (app.can_manage_tenant(m.tenant_id)
           or (m.outlet_id is not null
               and app.has_outlet_role(m.tenant_id, m.outlet_id, array['manager']::public.member_role[])))
  );
$$;

create policy profiles_select_managed_staff on public.profiles for select to authenticated
  using (app.can_see_staff_profile(user_id));

-- ---------------------------------------------------------------------------
-- 3. Ganti nama staf
-- ---------------------------------------------------------------------------
create or replace function public.set_staff_name(p_membership_id uuid, p_full_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  m public.memberships;
  v_name text := btrim(coalesce(p_full_name, ''));
begin
  if auth.uid() is null then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  if length(v_name) = 0 or length(v_name) > 60 then
    raise exception 'invalid_name' using errcode = '22023';
  end if;
  select * into m from public.memberships where id = p_membership_id;
  if not found or not app.can_manage_membership(m.tenant_id, m.outlet_id, m.role) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  -- Nama di profil terlihat oleh semua tenant tempat orang itu bergabung.
  if exists (select 1 from public.memberships o
             where o.user_id = m.user_id and o.tenant_id <> m.tenant_id) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  insert into public.profiles (user_id, full_name) values (m.user_id, v_name)
  on conflict (user_id) do update set full_name = excluded.full_name;
end $$;

revoke execute on function public.set_staff_name(uuid, text) from public, anon;
grant execute on function public.set_staff_name(uuid, text) to authenticated;
grant execute on function app.can_manage_membership(uuid, uuid, public.member_role) to authenticated;
grant execute on function app.can_see_staff_profile(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Shift terbuka mengunci staf
-- ---------------------------------------------------------------------------
create or replace function app.guard_staff_with_open_shift() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.outlet_id is null or not old.is_active then
    return new;
  end if;
  if (not new.is_active or new.role not in ('owner', 'manager', 'cashier'))
     and exists (select 1 from public.shifts s
                 where s.tenant_id = old.tenant_id and s.outlet_id = old.outlet_id
                   and s.cashier_id = old.user_id and s.status = 'open') then
    raise exception 'staff_has_open_shift' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_staff_with_open_shift before update of is_active, role on public.memberships
  for each row execute function app.guard_staff_with_open_shift();
