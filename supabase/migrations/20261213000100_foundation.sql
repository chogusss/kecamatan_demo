begin;

-- Pamulang Digital: identity, territorial scope and authorization foundation.
-- No production citizen records or administrative credentials are seeded.

create table public.villages (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  district text not null default 'Pamulang',
  municipality text not null default 'Tangerang Selatan',
  active boolean not null default true,
  is_demo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.neighborhoods (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  kind text not null check (kind in ('rt','rw')),
  code text not null,
  name text not null,
  parent_id uuid,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id,village_id),
  foreign key (parent_id,village_id) references public.neighborhoods(id,village_id),
  check ((kind='rw' and parent_id is null) or (kind='rt' and parent_id is not null)),
  check (parent_id is distinct from id)
);

create unique index neighborhoods_rw_code_unique on public.neighborhoods(village_id,code) where kind='rw';
create unique index neighborhoods_rt_code_unique on public.neighborhoods(village_id,parent_id,code) where kind='rt';

create function public.validate_neighborhood() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op='UPDATE' then
    if old.village_id is distinct from new.village_id or old.kind is distinct from new.kind or old.parent_id is distinct from new.parent_id then
      raise exception 'Structural neighborhood changes require a controlled migration';
    end if;
  end if;
  if new.kind='rt' and not exists(select 1 from public.neighborhoods n where n.id=new.parent_id and n.village_id=new.village_id and n.kind='rw') then
    raise exception 'RT must belong to an RW in the same village';
  end if;
  return new;
end;
$$;
create trigger neighborhoods_validate before insert or update on public.neighborhoods for each row execute function public.validate_neighborhood();

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (char_length(full_name)<=120),
  avatar_path text,
  active boolean not null default true,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.roles (
  code text primary key,
  name text not null,
  description text not null default '',
  scope_type text not null check (scope_type in ('self','neighborhood','village','global'))
);

create table public.permissions (
  code text primary key,
  description text not null
);

create table public.role_permissions (
  role_code text not null references public.roles(code) on delete cascade,
  permission_code text not null references public.permissions(code) on delete cascade,
  primary key (role_code,permission_code)
);

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  role_code text not null references public.roles(code),
  village_id uuid references public.villages(id),
  neighborhood_id uuid,
  assigned_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  foreign key (neighborhood_id,village_id) references public.neighborhoods(id,village_id),
  check (neighborhood_id is null or village_id is not null),
  unique nulls not distinct(user_id,role_code,village_id,neighborhood_id)
);
create index user_roles_user_idx on public.user_roles(user_id);
create index user_roles_scope_idx on public.user_roles(village_id,neighborhood_id);

create table public.neighborhood_members (
  id uuid primary key default gen_random_uuid(),
  neighborhood_id uuid not null references public.neighborhoods(id),
  user_id uuid not null references public.profiles(id) on delete cascade,
  position text not null check (char_length(position) between 1 and 120),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(neighborhood_id,user_id,position)
);

insert into public.roles(code,name,description,scope_type) values
('citizen','Warga','Akses informasi dan layanan milik sendiri','self'),
('rt_head','Ketua RT','Akses terbatas pada RT yang ditugaskan','neighborhood'),
('rw_head','Ketua RW','Akses RW dan RT di bawahnya','neighborhood'),
('service_officer','Petugas Pelayanan','Verifikasi layanan sesuai penugasan','village'),
('village_operator','Operator Kelurahan','Pengelolaan operasional wilayah','village'),
('village_admin','Admin Kelurahan','Administrasi wilayah kelurahan','village'),
('village_secretary','Sekretaris Kelurahan','Monitoring dan laporan wilayah','village'),
('village_head','Lurah','Monitoring dan persetujuan sesuai kewenangan','village'),
('super_admin','Super Admin','Administrasi sistem global','global');

insert into public.permissions(code,description) values
('citizen.access','Mengakses dashboard warga'),
('admin.access','Mengakses panel administrasi'),
('community.access','Mengakses dashboard RT/RW'),
('executive.access','Mengakses dashboard eksekutif'),
('services.submit','Mengajukan layanan pribadi'),
('services.read','Membaca permohonan sesuai cakupan'),
('services.verify','Memverifikasi permohonan'),
('services.approve','Menyetujui permohonan sesuai SOP'),
('services.manage','Mengelola katalog dan persyaratan'),
('complaints.submit','Mengajukan pengaduan pribadi'),
('complaints.read','Membaca pengaduan sesuai cakupan'),
('complaints.manage','Mengelola tindak lanjut pengaduan'),
('population.read','Membaca data penduduk sesuai cakupan'),
('population.manage','Mengelola data penduduk sesuai kewenangan'),
('neighborhoods.manage','Mengelola struktur RT/RW'),
('cms.manage','Mengelola konten'),
('cms.publish','Menerbitkan konten yang disetujui'),
('gis.manage','Mengelola data geografis'),
('budgets.manage','Mengelola informasi anggaran'),
('projects.manage','Mengelola program pembangunan'),
('businesses.manage','Memoderasi UMKM'),
('reports.read','Mengakses laporan yang diotorisasi'),
('reports.export','Mengekspor laporan yang diotorisasi'),
('users.read','Membaca akun sesuai cakupan'),
('users.manage','Mengelola akun melalui operasi server'),
('roles.manage','Mengelola penugasan akses melalui operasi server'),
('audit.read','Membaca audit log sesuai cakupan'),
('settings.manage','Mengelola pengaturan sistem'),
('integrations.manage','Mengelola konfigurasi integrasi nonrahasia'),
('ai.manage','Mengelola basis pengetahuan AI');

insert into public.role_permissions(role_code,permission_code)
select 'citizen',code from public.permissions where code in ('citizen.access','services.submit','complaints.submit');

insert into public.role_permissions(role_code,permission_code)
select r.role_code,p.code from (values ('rt_head'),('rw_head')) r(role_code)
cross join public.permissions p where p.code in ('community.access','services.read','complaints.read','reports.read');

insert into public.role_permissions(role_code,permission_code)
select 'service_officer',code from public.permissions where code in ('admin.access','services.read','services.verify','complaints.read','complaints.manage');

insert into public.role_permissions(role_code,permission_code)
select 'village_operator',code from public.permissions where code in ('admin.access','services.read','services.verify','complaints.read','complaints.manage','population.read','population.manage','cms.manage','gis.manage','businesses.manage','projects.manage','reports.read');

insert into public.role_permissions(role_code,permission_code)
select 'village_admin',code from public.permissions where code in ('admin.access','services.read','services.manage','complaints.read','complaints.manage','population.read','population.manage','neighborhoods.manage','cms.manage','cms.publish','gis.manage','budgets.manage','projects.manage','businesses.manage','reports.read','reports.export','users.read','audit.read');

insert into public.role_permissions(role_code,permission_code)
select 'village_secretary',code from public.permissions where code in ('admin.access','executive.access','services.read','complaints.read','reports.read','reports.export');

insert into public.role_permissions(role_code,permission_code)
select 'village_head',code from public.permissions where code in ('executive.access','services.read','services.approve','complaints.read','reports.read','reports.export');

insert into public.role_permissions(role_code,permission_code)
select 'super_admin',code from public.permissions where code in ('admin.access','users.read','users.manage','roles.manage','audit.read','settings.manage','integrations.manage','ai.manage');

create function public.validate_role_scope() returns trigger
language plpgsql set search_path='' as $$
declare scope text; neighborhood_kind text;
begin
  select r.scope_type into scope from public.roles r where r.code=new.role_code;
  if scope in ('self','global') and (new.village_id is not null or new.neighborhood_id is not null) then
    raise exception 'Invalid scope for self/global role';
  elsif scope='village' and (new.village_id is null or new.neighborhood_id is not null) then
    raise exception 'Village role requires village scope';
  elsif scope='neighborhood' then
    if new.village_id is null or new.neighborhood_id is null then raise exception 'Neighborhood scope required'; end if;
    select kind into neighborhood_kind from public.neighborhoods where id=new.neighborhood_id and village_id=new.village_id;
    if (new.role_code='rt_head' and neighborhood_kind is distinct from 'rt') or (new.role_code='rw_head' and neighborhood_kind is distinct from 'rw') then
      raise exception 'Invalid RT/RW assignment';
    end if;
  end if;
  return new;
end;
$$;
create trigger user_roles_validate before insert or update on public.user_roles for each row execute function public.validate_role_scope();

create function public.set_updated_at() returns trigger
language plpgsql set search_path='' as $$
begin new.updated_at=now(); return new; end;
$$;
create trigger profiles_touch before update on public.profiles for each row execute function public.set_updated_at();
create trigger villages_touch before update on public.villages for each row execute function public.set_updated_at();
create trigger neighborhoods_touch before update on public.neighborhoods for each row execute function public.set_updated_at();

-- Privileges are assigned from database relations, never from user metadata.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.profiles(id,full_name) values(new.id,left(trim(coalesce(new.raw_user_meta_data->>'full_name','')),120)) on conflict(id) do nothing;
  insert into public.user_roles(user_id,role_code) values(new.id,'citizen') on conflict do nothing;
  return new;
end;
$$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

insert into public.profiles(id,full_name)
select id,left(trim(coalesce(raw_user_meta_data->>'full_name','')),120) from auth.users on conflict(id) do nothing;
insert into public.user_roles(user_id,role_code)
select id,'citizen' from public.profiles on conflict do nothing;

create function public.is_active_user() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active);
$$;

create function public.has_permission(required_permission text,target_village uuid default null,target_neighborhood uuid default null) returns boolean
language sql stable security definer set search_path='' as $$
  select public.is_active_user() and exists(
    select 1 from public.user_roles ur
    join public.roles r on r.code=ur.role_code
    join public.role_permissions rp on rp.role_code=ur.role_code
    left join public.villages v on v.id=ur.village_id
    left join public.neighborhoods n on n.id=ur.neighborhood_id
    where ur.user_id=auth.uid() and rp.permission_code=required_permission
    and (r.scope_type='self' or coalesce(auth.jwt()->>'aal','aal1')='aal2')
    and (
      (r.scope_type='self' and target_village is null and target_neighborhood is null)
      or r.scope_type='global'
      or (r.scope_type='village' and v.active and target_village=ur.village_id and (target_neighborhood is null or exists(select 1 from public.neighborhoods tn where tn.id=target_neighborhood and tn.village_id=target_village and tn.active)))
      or (r.scope_type='neighborhood' and v.active and n.active and target_village=ur.village_id and target_neighborhood is not null and exists(select 1 from public.neighborhoods tn where tn.id=target_neighborhood and tn.village_id=target_village and tn.active and (tn.id=n.id or (n.kind='rw' and tn.parent_id=n.id))))
    )
  );
$$;

-- Safe account context: caller's own assignments only, not other users' data.
create function public.get_my_access() returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object(
    'active',public.is_active_user(),
    'aal',coalesce(auth.jwt()->>'aal','aal1'),
    'assignments',coalesce((select jsonb_agg(jsonb_build_object('role',ur.role_code,'village_id',ur.village_id,'neighborhood_id',ur.neighborhood_id,'permissions',(select coalesce(jsonb_agg(rp.permission_code),'[]'::jsonb) from public.role_permissions rp where rp.role_code=ur.role_code))) from public.user_roles ur left join public.villages v on v.id=ur.village_id left join public.neighborhoods n on n.id=ur.neighborhood_id where ur.user_id=auth.uid() and public.is_active_user() and (ur.village_id is null or v.active) and (ur.neighborhood_id is null or n.active)),'[]'::jsonb)
  );
$$;

alter table public.profiles enable row level security;
alter table public.roles enable row level security;
alter table public.permissions enable row level security;
alter table public.role_permissions enable row level security;
alter table public.user_roles enable row level security;
alter table public.villages enable row level security;
alter table public.neighborhoods enable row level security;
alter table public.neighborhood_members enable row level security;

revoke all on public.profiles,public.roles,public.permissions,public.role_permissions,public.user_roles,public.villages,public.neighborhoods,public.neighborhood_members from anon,authenticated;
grant select on public.profiles,public.roles,public.permissions,public.role_permissions,public.user_roles,public.neighborhood_members to authenticated;
grant update(full_name) on public.profiles to authenticated;
grant select on public.villages,public.neighborhoods to anon,authenticated;

create policy profiles_read_own on public.profiles for select to authenticated using(id=auth.uid());
create policy profiles_update_own on public.profiles for update to authenticated using(id=auth.uid() and active) with check(id=auth.uid() and active);
create policy roles_read on public.roles for select to authenticated using(public.is_active_user());
create policy permissions_read on public.permissions for select to authenticated using(public.is_active_user());
create policy role_permissions_read on public.role_permissions for select to authenticated using(public.is_active_user());
create policy user_roles_read_own on public.user_roles for select to authenticated using(user_id=auth.uid());
create policy villages_read_active on public.villages for select to anon,authenticated using(active);
create policy neighborhoods_read_active on public.neighborhoods for select to anon,authenticated using(active and exists(select 1 from public.villages v where v.id=village_id and v.active));
create policy neighborhood_members_read_own on public.neighborhood_members for select to authenticated using(user_id=auth.uid() and public.is_active_user());

revoke all on function public.handle_new_user() from public,anon,authenticated;
revoke all on function public.validate_role_scope() from public,anon,authenticated;
revoke all on function public.validate_neighborhood() from public,anon,authenticated;
revoke all on function public.set_updated_at() from public,anon,authenticated;
revoke all on function public.is_active_user() from public,anon,authenticated;
revoke all on function public.has_permission(text,uuid,uuid) from public,anon,authenticated;
revoke all on function public.get_my_access() from public,anon,authenticated;
grant execute on function public.is_active_user() to authenticated;
grant execute on function public.has_permission(text,uuid,uuid) to authenticated;
grant execute on function public.get_my_access() to authenticated;

-- Initial administrative assignments must be provisioned by a trusted operator.
-- No browser client can assign roles, change verification status, or activate accounts.
commit;
