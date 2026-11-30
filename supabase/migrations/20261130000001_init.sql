-- 20261130000001_init.sql
-- Fondasi multi-tenant: tenant, langganan, cabang, user, perangkat, menu.
-- Aturan: GLOSSARY.md, ADR-0002 (uang integer), ADR-0004 (RLS).
-- Uang = bigint rupiah. Persen = basis poin (1000 = 10%).

create schema if not exists app;

-- ---------------------------------------------------------------------------
-- Tipe
-- ---------------------------------------------------------------------------
create type public.subscription_status as enum ('trial', 'active', 'past_due', 'grace', 'suspended');
create type public.member_role as enum ('owner', 'manager', 'cashier', 'kitchen');
create type public.device_mode as enum ('pos', 'kds');

-- ---------------------------------------------------------------------------
-- Util
-- ---------------------------------------------------------------------------
create or replace function app.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Tenant & langganan
-- ---------------------------------------------------------------------------
create table public.tenants (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(trim(name)) > 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.subscriptions (
  id                  uuid primary key default gen_random_uuid(),
  tenant_id           uuid not null unique references public.tenants(id) on delete cascade,
  status              public.subscription_status not null default 'trial',
  plan_code           text not null default 'pilot',
  max_outlets         int not null default 1 check (max_outlets >= 0),
  max_users           int not null default 3 check (max_users >= 0),
  max_devices         int not null default 1 check (max_devices >= 0),
  current_period_end  date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

-- Feature flag & pengaturan per tenant (dinamis tanpa rilis ulang aplikasi).
create table public.tenant_settings (
  tenant_id   uuid primary key references public.tenants(id) on delete cascade,
  features    jsonb not null default '{}'::jsonb,
  updated_at  timestamptz not null default now()
);

create table public.brands (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null references public.tenants(id) on delete cascade,
  name        text not null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id)
);

-- Cabang. Pengaturan hitung (pajak, service, pembulatan) dibaca packages/core.
create table public.outlets (
  id                  uuid primary key default gen_random_uuid(),
  tenant_id           uuid not null references public.tenants(id) on delete cascade,
  brand_id            uuid,
  name                text not null check (length(trim(name)) > 0),
  timezone            text not null default 'Asia/Jakarta',
  tax_bps             int not null default 1000 check (tax_bps between 0 and 10000),
  prices_include_tax  boolean not null default false,
  service_charge_bps  int not null default 0 check (service_charge_bps between 0 and 10000),
  tax_on_service      boolean not null default true,
  rounding_unit       int not null default 0 check (rounding_unit in (0, 100, 500, 1000)),
  is_active           boolean not null default true,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  deleted_at          timestamptz,
  unique (tenant_id, id),
  foreign key (tenant_id, brand_id) references public.brands(tenant_id, id),
  -- MVP: harga inklusif PB1 belum mendukung service charge (lihat test_vectors/README.md).
  constraint inclusive_tax_without_service check (not (prices_include_tax and service_charge_bps > 0))
);

-- ---------------------------------------------------------------------------
-- User & keanggotaan
-- ---------------------------------------------------------------------------
create table public.profiles (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  phone       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.memberships (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null references public.tenants(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  outlet_id   uuid,               -- null = berlaku untuk seluruh tenant
  role        public.member_role not null,
  is_active   boolean not null default true,
  pin_hash    text,               -- PIN kasir (hash), disinkron ke perangkat untuk login offline
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  unique nulls not distinct (tenant_id, user_id, outlet_id),
  constraint owner_is_tenant_wide check (role <> 'owner' or outlet_id is null),
  constraint staff_needs_outlet check (role not in ('cashier', 'kitchen') or outlet_id is not null)
);
create index memberships_user_idx on public.memberships(user_id) where is_active;

create table public.devices (
  id             uuid primary key default gen_random_uuid(),
  tenant_id      uuid not null references public.tenants(id) on delete cascade,
  outlet_id      uuid not null,
  name           text not null,
  mode           public.device_mode not null default 'pos',
  registered_by  uuid references auth.users(id),
  last_seen_at   timestamptz,
  is_active      boolean not null default true,
  revoked_at     timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id)
);

-- ---------------------------------------------------------------------------
-- Menu (tingkat tenant; harga bisa ditimpa per cabang)
-- ---------------------------------------------------------------------------
create table public.categories (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null references public.tenants(id) on delete cascade,
  name        text not null,
  sort_order  int not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id)
);

create table public.products (
  id           uuid primary key default gen_random_uuid(),
  tenant_id    uuid not null references public.tenants(id) on delete cascade,
  category_id  uuid,
  name         text not null check (length(trim(name)) > 0),
  base_price   bigint not null check (base_price >= 0),
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz,
  unique (tenant_id, id),
  foreign key (tenant_id, category_id) references public.categories(tenant_id, id)
);

create table public.product_variants (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null,
  product_id  uuid not null,
  name        text not null,
  price       bigint not null check (price >= 0),
  sort_order  int not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id),
  foreign key (tenant_id, product_id) references public.products(tenant_id, id) on delete cascade
);

create table public.modifier_groups (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null references public.tenants(id) on delete cascade,
  name        text not null,
  min_select  int not null default 0 check (min_select >= 0),
  max_select  int not null default 1 check (max_select >= 1),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id),
  check (min_select <= max_select)
);

create table public.modifiers (
  id                 uuid primary key default gen_random_uuid(),
  tenant_id          uuid not null,
  modifier_group_id  uuid not null,
  name               text not null,
  price              bigint not null default 0 check (price >= 0),
  sort_order         int not null default 0,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  deleted_at         timestamptz,
  foreign key (tenant_id, modifier_group_id) references public.modifier_groups(tenant_id, id) on delete cascade
);

create table public.product_modifier_groups (
  tenant_id          uuid not null,
  product_id         uuid not null,
  modifier_group_id  uuid not null,
  sort_order         int not null default 0,
  primary key (product_id, modifier_group_id),
  foreign key (tenant_id, product_id) references public.products(tenant_id, id) on delete cascade,
  foreign key (tenant_id, modifier_group_id) references public.modifier_groups(tenant_id, id) on delete cascade
);

create table public.outlet_prices (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null,
  outlet_id   uuid not null,
  product_id  uuid not null,
  variant_id  uuid,
  price       bigint not null check (price >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id) on delete cascade,
  foreign key (tenant_id, product_id) references public.products(tenant_id, id) on delete cascade,
  foreign key (tenant_id, variant_id) references public.product_variants(tenant_id, id) on delete cascade,
  unique nulls not distinct (outlet_id, product_id, variant_id)
);

-- updated_at otomatis
do $$
declare t text;
begin
  foreach t in array array['tenants','subscriptions','tenant_settings','brands','outlets','profiles',
                           'memberships','devices','categories','products','product_variants',
                           'modifier_groups','modifiers','outlet_prices']
  loop
    execute format('create trigger touch_updated_at before update on public.%I
                    for each row execute function app.touch_updated_at()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Fungsi akses (satu-satunya tempat logika hak akses; ADR-0004)
-- ---------------------------------------------------------------------------
create or replace function app.is_tenant_member(p_tenant uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = p_tenant and m.user_id = auth.uid() and m.is_active
  );
$$;

create or replace function app.has_tenant_role(p_tenant uuid, p_roles public.member_role[]) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = p_tenant and m.user_id = auth.uid() and m.is_active
      and m.outlet_id is null and m.role = any (p_roles)
  );
$$;

create or replace function app.has_outlet_access(p_tenant uuid, p_outlet uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = p_tenant and m.user_id = auth.uid() and m.is_active
      and (m.outlet_id is null or m.outlet_id = p_outlet)
  );
$$;

create or replace function app.has_outlet_role(p_tenant uuid, p_outlet uuid, p_roles public.member_role[]) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = p_tenant and m.user_id = auth.uid() and m.is_active
      and (m.outlet_id is null or m.outlet_id = p_outlet)
      and m.role = any (p_roles)
  );
$$;

create or replace function app.shares_tenant_with(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships mine
    join public.memberships theirs on theirs.tenant_id = mine.tenant_id
    where mine.user_id = auth.uid() and mine.is_active
      and theirs.user_id = p_user and theirs.is_active
  );
$$;

-- Pengelola menu tingkat tenant: owner, atau manager yang tidak terikat satu cabang.
create or replace function app.can_manage_tenant(p_tenant uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select app.has_tenant_role(p_tenant, array['owner','manager']::public.member_role[]);
$$;

-- ---------------------------------------------------------------------------
-- Kuota langganan (ditegakkan di database; ADR-0004)
-- ---------------------------------------------------------------------------
create or replace function app.lock_subscription_for_growth(p_tenant uuid)
returns public.subscriptions
language plpgsql security definer set search_path = '' as $$
declare s public.subscriptions;
begin
  select * into s from public.subscriptions where tenant_id = p_tenant for update;
  if not found then
    raise exception 'subscription_missing' using errcode = 'P0001';
  end if;
  if s.status in ('grace', 'suspended') then
    raise exception 'subscription_inactive:%', s.status using errcode = 'P0001';
  end if;
  return s;
end $$;

create or replace function app.enforce_outlet_quota() returns trigger
language plpgsql security definer set search_path = '' as $$
declare s public.subscriptions; n int;
begin
  s := app.lock_subscription_for_growth(new.tenant_id);
  select count(*) into n from public.outlets
   where tenant_id = new.tenant_id and is_active and deleted_at is null;
  if n >= s.max_outlets then
    raise exception 'quota_exceeded:outlets' using errcode = 'P0001';
  end if;
  return new;
end $$;

create or replace function app.enforce_user_quota() returns trigger
language plpgsql security definer set search_path = '' as $$
declare s public.subscriptions; n int;
begin
  if not new.is_active then return new; end if;
  -- User yang sudah aktif di tenant ini tidak dihitung dua kali.
  if exists (select 1 from public.memberships
             where tenant_id = new.tenant_id and user_id = new.user_id and is_active
               and id <> new.id) then
    return new;
  end if;
  s := app.lock_subscription_for_growth(new.tenant_id);
  select count(distinct user_id) into n from public.memberships
   where tenant_id = new.tenant_id and is_active and id <> new.id;
  if n >= s.max_users then
    raise exception 'quota_exceeded:users' using errcode = 'P0001';
  end if;
  return new;
end $$;

create or replace function app.enforce_device_quota() returns trigger
language plpgsql security definer set search_path = '' as $$
declare s public.subscriptions; n int;
begin
  if not new.is_active then return new; end if;
  s := app.lock_subscription_for_growth(new.tenant_id);
  select count(*) into n from public.devices
   where tenant_id = new.tenant_id and is_active and id <> new.id;
  if n >= s.max_devices then
    raise exception 'quota_exceeded:devices' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger outlet_quota before insert on public.outlets
  for each row execute function app.enforce_outlet_quota();
create trigger outlet_quota_reactivate before update of is_active, deleted_at on public.outlets
  for each row when (new.is_active and new.deleted_at is null and not (old.is_active and old.deleted_at is null))
  execute function app.enforce_outlet_quota();
create trigger user_quota before insert or update of is_active on public.memberships
  for each row execute function app.enforce_user_quota();
create trigger device_quota before insert or update of is_active on public.devices
  for each row execute function app.enforce_device_quota();

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
alter table public.tenants                 enable row level security;
alter table public.subscriptions           enable row level security;
alter table public.tenant_settings         enable row level security;
alter table public.brands                  enable row level security;
alter table public.outlets                 enable row level security;
alter table public.profiles                enable row level security;
alter table public.memberships             enable row level security;
alter table public.devices                 enable row level security;
alter table public.categories              enable row level security;
alter table public.products                enable row level security;
alter table public.product_variants        enable row level security;
alter table public.modifier_groups         enable row level security;
alter table public.modifiers               enable row level security;
alter table public.product_modifier_groups enable row level security;
alter table public.outlet_prices           enable row level security;

-- Tenant: anggota bisa lihat; owner bisa ubah nama. Pembuatan tenant lewat Edge Function (service role).
create policy tenants_select on public.tenants for select to authenticated
  using (app.is_tenant_member(id));
create policy tenants_update on public.tenants for update to authenticated
  using (app.has_tenant_role(id, array['owner']::public.member_role[]))
  with check (app.has_tenant_role(id, array['owner']::public.member_role[]));

-- Langganan: hanya baca dari klien; diubah oleh sistem penagihan (service role).
create policy subscriptions_select on public.subscriptions for select to authenticated
  using (app.is_tenant_member(tenant_id));

create policy tenant_settings_select on public.tenant_settings for select to authenticated
  using (app.is_tenant_member(tenant_id));
create policy tenant_settings_update on public.tenant_settings for update to authenticated
  using (app.has_tenant_role(tenant_id, array['owner']::public.member_role[]))
  with check (app.has_tenant_role(tenant_id, array['owner']::public.member_role[]));

-- Cabang
create policy outlets_select on public.outlets for select to authenticated
  using (app.has_outlet_access(tenant_id, id));
create policy outlets_insert on public.outlets for insert to authenticated
  with check (app.has_tenant_role(tenant_id, array['owner']::public.member_role[]));
create policy outlets_update on public.outlets for update to authenticated
  using (app.has_outlet_role(tenant_id, id, array['owner','manager']::public.member_role[]))
  with check (app.has_outlet_role(tenant_id, id, array['owner','manager']::public.member_role[]));

-- Profil: diri sendiri, atau sesama anggota tenant.
create policy profiles_select on public.profiles for select to authenticated
  using (user_id = auth.uid() or app.shares_tenant_with(user_id));
create policy profiles_upsert_self on public.profiles for insert to authenticated
  with check (user_id = auth.uid());
create policy profiles_update_self on public.profiles for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Keanggotaan: lihat milik sendiri, atau semua bila pengelola tenant / manager cabang itu.
create policy memberships_select on public.memberships for select to authenticated
  using (user_id = auth.uid()
         or app.can_manage_tenant(tenant_id)
         or (outlet_id is not null and app.has_outlet_role(tenant_id, outlet_id, array['manager']::public.member_role[])));
-- Owner mengatur semua; manager cabang hanya boleh menambah/ubah kasir & dapur di cabangnya.
create policy memberships_write_owner on public.memberships for all to authenticated
  using (app.has_tenant_role(tenant_id, array['owner']::public.member_role[]))
  with check (app.has_tenant_role(tenant_id, array['owner']::public.member_role[]));
create policy memberships_write_manager on public.memberships for all to authenticated
  using (outlet_id is not null and role in ('cashier','kitchen')
         and app.has_outlet_role(tenant_id, outlet_id, array['manager']::public.member_role[]))
  with check (outlet_id is not null and role in ('cashier','kitchen')
         and app.has_outlet_role(tenant_id, outlet_id, array['manager']::public.member_role[]));

-- Perangkat: didaftarkan owner/manager cabang.
create policy devices_select on public.devices for select to authenticated
  using (app.has_outlet_access(tenant_id, outlet_id));
create policy devices_write on public.devices for all to authenticated
  using (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager']::public.member_role[]))
  with check (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager']::public.member_role[]));

-- Menu tingkat tenant: semua anggota baca, pengelola tenant tulis.
do $$
declare t text;
begin
  foreach t in array array['brands','categories','products','product_variants','modifier_groups',
                           'modifiers','product_modifier_groups']
  loop
    execute format('create policy %1$s_select on public.%1$I for select to authenticated
                    using (app.is_tenant_member(tenant_id))', t);
    execute format('create policy %1$s_write on public.%1$I for all to authenticated
                    using (app.can_manage_tenant(tenant_id))
                    with check (app.can_manage_tenant(tenant_id))', t);
  end loop;
end $$;

-- Harga per cabang: anggota cabang baca, owner/manager cabang tulis.
create policy outlet_prices_select on public.outlet_prices for select to authenticated
  using (app.has_outlet_access(tenant_id, outlet_id));
create policy outlet_prices_write on public.outlet_prices for all to authenticated
  using (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager']::public.member_role[]))
  with check (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager']::public.member_role[]));

-- ---------------------------------------------------------------------------
-- Grant (Supabase sejak 30 Okt 2026 tidak mengekspos tabel public secara default)
-- ---------------------------------------------------------------------------
grant usage on schema public to authenticated;
grant usage on schema app to authenticated;
grant execute on all functions in schema app to authenticated;
revoke execute on function app.lock_subscription_for_growth(uuid) from authenticated;
grant select, update on public.tenants to authenticated;
grant select on public.subscriptions to authenticated;
grant select, update on public.tenant_settings to authenticated;
grant select, insert, update on public.outlets to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.memberships to authenticated;
grant select, insert, update on public.devices to authenticated;
grant select, insert, update, delete on
  public.brands, public.categories, public.products, public.product_variants,
  public.modifier_groups, public.modifiers, public.product_modifier_groups, public.outlet_prices
  to authenticated;
