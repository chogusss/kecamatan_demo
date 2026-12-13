begin;

-- All records in this migration are demonstration data, not official government records.

create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  fiscal_year integer not null check(fiscal_year between 2000 and 2100),
  code text not null check(char_length(code) between 1 and 60),
  title text not null check(char_length(title) between 2 and 200),
  category text not null check(char_length(category) between 2 and 120),
  allocated_amount numeric(18,2) not null check(allocated_amount>=0),
  description text not null default '' check(char_length(description)<=5000),
  source_label text not null default 'Data simulasi',
  source_date date,
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(village_id,fiscal_year,code),
  unique(id,village_id)
);

create table public.budget_realizations (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  budget_id uuid not null,
  transaction_date date not null,
  amount numeric(18,2) not null check(amount>0),
  description text not null default '' check(char_length(description)<=2000),
  reference_label text not null default '' check(char_length(reference_label)<=120),
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(budget_id,village_id) references public.budgets(id,village_id)
);

create table public.development_projects (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid,
  budget_id uuid,
  code text not null check(char_length(code) between 1 and 60),
  title text not null check(char_length(title) between 2 and 200),
  description text not null default '' check(char_length(description)<=10000),
  category text not null default 'Infrastruktur',
  location_label text not null default '' check(char_length(location_label)<=300),
  latitude double precision check(latitude between -90 and 90),
  longitude double precision check(longitude between -180 and 180),
  planned_start date,
  planned_end date,
  allocated_amount numeric(18,2) not null default 0 check(allocated_amount>=0),
  status text not null default 'planned' check(status in ('planned','in_progress','completed','delayed','cancelled')),
  progress integer not null default 0 check(progress between 0 and 100),
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(village_id,code),
  unique(id,village_id),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id),
  foreign key(budget_id,village_id) references public.budgets(id,village_id),
  check((latitude is null)=(longitude is null)),
  check(planned_end is null or planned_start is null or planned_end>=planned_start),
  check(status<>'completed' or progress=100),
  check(status<>'planned' or progress=0)
);

create table public.project_updates (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  project_id uuid not null,
  update_date date not null default current_date,
  progress integer not null check(progress between 0 and 100),
  status text not null check(status in ('planned','in_progress','completed','delayed','cancelled')),
  description text not null check(char_length(trim(description)) between 5 and 5000),
  photo_url text check(photo_url is null or (photo_url ~ '^https://' and char_length(photo_url)<=2000)),
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(project_id,village_id) references public.development_projects(id,village_id),
  check(status<>'completed' or progress=100),
  check(status<>'planned' or progress=0)
);

create table public.businesses (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid,
  slug text not null check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug)<=160),
  name text not null check(char_length(trim(name)) between 2 and 160),
  category text not null check(category in ('Kuliner','Fashion','Kerajinan','Jasa','Retail','Pertanian','Teknologi','Lainnya')),
  description text not null default '' check(char_length(description)<=5000),
  location_label text not null default '' check(char_length(location_label)<=300),
  contact_url text check(contact_url is null or (contact_url ~ '^https://' and char_length(contact_url)<=2000)),
  cover_url text check(cover_url is null or (cover_url ~ '^https://' and char_length(cover_url)<=2000)),
  consent_confirmed boolean not null default false,
  moderation_status text not null default 'draft' check(moderation_status in ('draft','in_review','approved','rejected','archived')),
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id),
  unique(village_id,slug),
  unique(id,village_id),
  check(not published or (consent_confirmed and moderation_status='approved'))
);

create table public.business_products (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  business_id uuid not null,
  name text not null check(char_length(trim(name)) between 2 and 160),
  description text not null default '' check(char_length(description)<=3000),
  price_rupiah numeric(18,2) check(price_rupiah>=0),
  image_url text check(image_url is null or (image_url ~ '^https://' and char_length(image_url)<=2000)),
  available boolean not null default true,
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(business_id,village_id) references public.businesses(id,village_id)
);

create table public.map_layers (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  code text not null check(code ~ '^[a-z0-9_]+$' and char_length(code)<=80),
  name text not null check(char_length(name) between 2 and 120),
  category text not null check(category in ('boundary','population','education','health','religion','infrastructure','business','environment','flood','complaints_aggregate','development')),
  description text not null default '' check(char_length(description)<=3000),
  geojson jsonb not null default '{"type":"FeatureCollection","features":[]}'::jsonb,
  color text not null default '#047857' check(color ~ '^#[0-9A-Fa-f]{6}$'),
  source_label text not null default 'Data simulasi',
  source_date date,
  visible_by_default boolean not null default false,
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(village_id,code),
  check(jsonb_typeof(geojson)='object' and coalesce(geojson->>'type','')='FeatureCollection' and coalesce(jsonb_typeof(geojson->'features'),'')='array' and octet_length(geojson::text)<=2000000)
);

create table public.public_facilities (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid,
  name text not null check(char_length(name) between 2 and 160),
  category text not null check(category in ('government','education','health','religion','transport','recreation','infrastructure','emergency','other')),
  address_label text not null default '' check(char_length(address_label)<=500),
  description text not null default '' check(char_length(description)<=3000),
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  source_label text not null default 'Data simulasi',
  source_date date,
  published boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id)
);

-- Shared publication policies. Child records also require a published parent.
do $$
declare m record; public_condition text;
begin
  for m in select * from (values
    ('budgets','budgets.manage',''),
    ('budget_realizations','budgets.manage',' and exists(select 1 from public.budgets b where b.id=budget_id and b.published and b.is_demo)'),
    ('development_projects','projects.manage',''),
    ('project_updates','projects.manage',' and exists(select 1 from public.development_projects p where p.id=project_id and p.published and p.is_demo)'),
    ('businesses','businesses.manage',' and consent_confirmed and moderation_status=''approved'''),
    ('business_products','businesses.manage',' and available and exists(select 1 from public.businesses b where b.id=business_id and b.published and b.consent_confirmed and b.moderation_status=''approved'')'),
    ('map_layers','gis.manage',''),
    ('public_facilities','gis.manage','')
  ) as definitions(table_name,permission_code,extra_condition)
  loop
    execute format('alter table public.%I enable row level security',m.table_name);
    execute format('revoke all on public.%I from anon,authenticated',m.table_name);
    execute format('grant select on public.%I to anon,authenticated',m.table_name);
    execute format('create index %I on public.%I(village_id,published)',m.table_name||'_scope_idx',m.table_name);
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()',m.table_name||'_touch',m.table_name);
    public_condition:=format('published and is_demo and exists(select 1 from public.villages v where v.id=%I.village_id and v.active and v.is_demo)',m.table_name)||m.extra_condition;
    execute format('create policy public_read on public.%I for select to anon,authenticated using(%s)',m.table_name,public_condition);
    execute format('create policy staff_read on public.%I for select to authenticated using(is_demo and public.has_permission(%L,village_id,null))',m.table_name,m.permission_code);
    execute format('create policy staff_insert on public.%I for insert to authenticated with check(is_demo and public.has_permission(%L,village_id,null) and exists(select 1 from public.villages v where v.id=%I.village_id and v.active and v.is_demo))',m.table_name,m.permission_code,m.table_name);
    execute format('create policy staff_update on public.%I for update to authenticated using(is_demo and public.has_permission(%L,village_id,null)) with check(is_demo and public.has_permission(%L,village_id,null) and exists(select 1 from public.villages v where v.id=%I.village_id and v.active and v.is_demo))',m.table_name,m.permission_code,m.permission_code,m.table_name);
  end loop;
end;
$$;

-- Column-level mutation privileges keep IDs and territorial ownership immutable.
grant insert(village_id,fiscal_year,code,title,category,allocated_amount,description,source_label,source_date,published),update(fiscal_year,code,title,category,allocated_amount,description,source_label,source_date,published) on public.budgets to authenticated;
grant insert(village_id,budget_id,transaction_date,amount,description,reference_label,published),update(transaction_date,amount,description,reference_label,published) on public.budget_realizations to authenticated;
grant insert(village_id,neighborhood_id,budget_id,code,title,description,category,location_label,latitude,longitude,planned_start,planned_end,allocated_amount,published),update(code,title,description,category,location_label,latitude,longitude,planned_start,planned_end,allocated_amount,published) on public.development_projects to authenticated;
grant insert(village_id,neighborhood_id,slug,name,category,description,location_label,contact_url,cover_url,consent_confirmed),update(slug,name,category,description,location_label,contact_url,cover_url,consent_confirmed) on public.businesses to authenticated;
grant insert(village_id,business_id,name,description,price_rupiah,image_url,available,published),update(name,description,price_rupiah,image_url,available,published) on public.business_products to authenticated;
grant insert(village_id,code,name,category,description,geojson,color,source_label,source_date,visible_by_default,published),update(code,name,category,description,geojson,color,source_label,source_date,visible_by_default,published) on public.map_layers to authenticated;
grant insert(village_id,neighborhood_id,name,category,address_label,description,latitude,longitude,source_label,source_date,published),update(name,category,address_label,description,latitude,longitude,source_label,source_date,published) on public.public_facilities to authenticated;

-- Record progress and update the project in one transaction.
create function public.record_project_update(p_project_id uuid,p_progress integer,p_status text,p_description text,p_photo_url text default null,p_published boolean default false) returns public.project_updates
language plpgsql security definer set search_path='' as $$
declare p public.development_projects; u public.project_updates;
begin
  select * into p from public.development_projects where id=p_project_id and is_demo for update;
  if not found then raise exception 'Project unavailable' using errcode='42501'; end if;
  if not public.has_permission('projects.manage',p.village_id,p.neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=p.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  if p_progress is null or p_progress not between 0 and 100 or p_status is null or p_status not in ('planned','in_progress','completed','delayed','cancelled') or p_description is null then raise exception 'Invalid progress' using errcode='22023'; end if;
  if p.status in ('completed','cancelled') then raise exception 'Project already finalized' using errcode='22023'; end if;
  if p_progress<p.progress then raise exception 'Progress correction requires a controlled review' using errcode='22023'; end if;
  if p.published and not coalesce(p_published,false) then raise exception 'Updates to published projects must also be public' using errcode='22023'; end if;
  update public.development_projects set progress=p_progress,status=p_status where id=p.id;
  insert into public.project_updates(village_id,project_id,progress,status,description,photo_url,published) values(p.village_id,p.id,p_progress,p_status,trim(p_description),p_photo_url,coalesce(p_published,false)) returning * into u;
  return u;
end;
$$;

-- Editing an approved business withdraws publication and returns it to review.
create function public.reset_business_review() returns trigger
language plpgsql set search_path='' as $$
begin
  if row(new.slug,new.name,new.category,new.description,new.location_label,new.contact_url,new.cover_url,new.consent_confirmed) is distinct from row(old.slug,old.name,old.category,old.description,old.location_label,old.contact_url,old.cover_url,old.consent_confirmed) then
    new.published:=false;
    new.moderation_status:='draft';
  end if;
  return new;
end;
$$;
create trigger businesses_reset_review before update on public.businesses for each row execute function public.reset_business_review();

create function public.moderate_business(p_business_id uuid,p_next_status text,p_publish boolean default false) returns public.businesses
language plpgsql security definer set search_path='' as $$
declare b public.businesses; allowed boolean:=false;
begin
  select * into b from public.businesses where id=p_business_id and is_demo for update;
  if not found then raise exception 'Business unavailable' using errcode='42501'; end if;
  if not public.has_permission('businesses.manage',b.village_id,b.neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=b.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  allowed:=case when b.moderation_status='draft' then p_next_status='in_review' when b.moderation_status='in_review' then p_next_status in ('approved','rejected','draft') when b.moderation_status='approved' then p_next_status in ('approved','archived','draft') when b.moderation_status in ('rejected','archived') then p_next_status='draft' else false end;
  if not coalesce(allowed,false) then raise exception 'Invalid moderation transition' using errcode='22023'; end if;
  if coalesce(p_publish,false) and (p_next_status<>'approved' or not b.consent_confirmed) then raise exception 'Consent and approval are required' using errcode='22023'; end if;
  update public.businesses set moderation_status=p_next_status,published=coalesce(p_publish,false) where id=b.id returning * into b;
  return b;
end;
$$;

-- Transparent totals use visible records and respect underlying RLS.
create view public.budget_summary with(security_invoker=true) as
select b.id,b.village_id,b.fiscal_year,b.code,b.title,b.category,b.allocated_amount,b.published,b.is_demo,
coalesce(sum(r.amount),0) as realized_amount,
case when b.allocated_amount>0 then round(coalesce(sum(r.amount),0)*100/b.allocated_amount,2) else null end as realization_percent
from public.budgets b left join public.budget_realizations r on r.budget_id=b.id and r.village_id=b.village_id
group by b.id;
revoke all on public.budget_summary from anon,authenticated;
grant select on public.budget_summary to anon,authenticated;

revoke all on function public.record_project_update(uuid,integer,text,text,text,boolean),public.reset_business_review(),public.moderate_business(uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.record_project_update(uuid,integer,text,text,text,boolean),public.moderate_business(uuid,text,boolean) to authenticated;

-- GeoJSON must contain reviewed synthetic/public features only. Do not publish household points or individual complaints.
-- No payments, official flood warnings, commercial transactions or external data integrations are enabled.
commit;
