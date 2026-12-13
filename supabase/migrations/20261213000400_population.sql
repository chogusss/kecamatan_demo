begin;

-- Population management: synthetic records only. No real NIK or KK storage.
create table public.households (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid not null,
  reference_number text not null default ('DEMO-KK-' || upper(replace(gen_random_uuid()::text,'-',''))),
  address_label text not null default 'Alamat simulasi' check(char_length(address_label)<=300),
  active boolean not null default true,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id),
  unique(id,village_id,neighborhood_id),
  unique(reference_number)
);

create table public.residents (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid not null,
  household_id uuid not null,
  reference_number text not null default ('DEMO-PDD-' || upper(replace(gen_random_uuid()::text,'-',''))),
  full_name text not null check(char_length(trim(full_name)) between 2 and 120),
  birth_date date not null check(birth_date>=date '1900-01-01'),
  gender text not null check(gender in ('male','female','unspecified')),
  family_relationship text not null check(family_relationship in ('head','spouse','child','parent','other')),
  education text not null default 'Belum ditentukan' check(char_length(education)<=120),
  occupation text not null default 'Belum ditentukan' check(char_length(occupation)<=120),
  marital_status text not null default 'unspecified' check(marital_status in ('single','married','divorced','widowed','unspecified')),
  status text not null default 'active' check(status in ('active','moved','deceased','archived')),
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(household_id,village_id,neighborhood_id) references public.households(id,village_id,neighborhood_id),
  unique(reference_number),
  unique(id,village_id,neighborhood_id)
);

create unique index residents_active_household_head on public.residents(household_id) where family_relationship='head' and status='active';
create index residents_scope_idx on public.residents(village_id,neighborhood_id,status);
create index residents_household_idx on public.residents(household_id);
create index residents_name_idx on public.residents(lower(full_name));
create index households_scope_idx on public.households(village_id,neighborhood_id,active);

create table public.population_events (
  id uuid primary key default gen_random_uuid(),
  resident_id uuid not null,
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid not null,
  event_type text not null check(event_type in ('birth','death','move_in','move_out','correction')),
  event_date date not null,
  note text not null default '' check(char_length(note)<=2000),
  recorded_by uuid not null references public.profiles(id),
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  foreign key(resident_id,village_id,neighborhood_id) references public.residents(id,village_id,neighborhood_id)
);
create index population_events_scope_idx on public.population_events(village_id,neighborhood_id,event_date desc);

create function public.validate_demo_household() returns trigger
language plpgsql set search_path='' as $$
begin
  if not exists(select 1 from public.villages v join public.neighborhoods n on n.village_id=v.id where v.id=new.village_id and v.active and v.is_demo and n.id=new.neighborhood_id and n.active and n.kind='rt') then
    raise exception 'An active demo RT is required' using errcode='22023';
  end if;
  if tg_op='UPDATE' then
    if new.village_id is distinct from old.village_id or new.neighborhood_id is distinct from old.neighborhood_id then raise exception 'Household transfer requires a controlled workflow' using errcode='22023'; end if;
  end if;
  return new;
end;
$$;

create function public.validate_demo_resident() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.birth_date>current_date then raise exception 'Invalid birth date' using errcode='22023'; end if;
  if not exists(select 1 from public.households h join public.villages v on v.id=h.village_id join public.neighborhoods n on n.id=h.neighborhood_id and n.village_id=h.village_id where h.id=new.household_id and h.village_id=new.village_id and h.neighborhood_id=new.neighborhood_id and h.is_demo and h.active and v.is_demo and v.active and n.active and n.kind='rt') then raise exception 'Active demo household required' using errcode='22023'; end if;
  if tg_op='UPDATE' then
    if new.village_id is distinct from old.village_id or new.neighborhood_id is distinct from old.neighborhood_id or new.household_id is distinct from old.household_id then raise exception 'Resident transfer requires a controlled workflow' using errcode='22023'; end if;
  end if;
  return new;
end;
$$;

create trigger households_validate before insert or update on public.households for each row execute function public.validate_demo_household();
create trigger residents_validate before insert or update on public.residents for each row execute function public.validate_demo_resident();
create trigger households_touch before update on public.households for each row execute function public.set_updated_at();
create trigger residents_touch before update on public.residents for each row execute function public.set_updated_at();

alter table public.households enable row level security;
alter table public.residents enable row level security;
alter table public.population_events enable row level security;

revoke all on public.households,public.residents,public.population_events from anon,authenticated;
grant select on public.households,public.residents,public.population_events to authenticated;
grant insert(village_id,neighborhood_id,address_label),update(address_label) on public.households to authenticated;
grant insert(village_id,neighborhood_id,household_id,full_name,birth_date,gender,family_relationship,education,occupation,marital_status),update(full_name,birth_date,gender,family_relationship,education,occupation,marital_status) on public.residents to authenticated;

create policy households_read on public.households for select to authenticated using(is_demo and public.has_permission('population.read',village_id,neighborhood_id));
create policy households_insert on public.households for insert to authenticated with check(is_demo and public.has_permission('population.manage',village_id,neighborhood_id));
create policy households_update on public.households for update to authenticated using(is_demo and public.has_permission('population.manage',village_id,neighborhood_id)) with check(is_demo and public.has_permission('population.manage',village_id,neighborhood_id));

create policy residents_read on public.residents for select to authenticated using(is_demo and public.has_permission('population.read',village_id,neighborhood_id));
create policy residents_insert on public.residents for insert to authenticated with check(is_demo and public.has_permission('population.manage',village_id,neighborhood_id));
create policy residents_update on public.residents for update to authenticated using(is_demo and public.has_permission('population.manage',village_id,neighborhood_id)) with check(is_demo and public.has_permission('population.manage',village_id,neighborhood_id));
create policy population_events_read on public.population_events for select to authenticated using(is_demo and public.has_permission('population.read',village_id,neighborhood_id));

-- Status changes must pass through an audited backend operation.
create function public.record_population_event(p_resident_id uuid,p_event_type text,p_event_date date,p_note text default '') returns public.population_events
language plpgsql security definer set search_path='' as $$
declare r public.residents; e public.population_events; new_status text; note_text text:=trim(coalesce(p_note,''));
begin
  select * into r from public.residents where id=p_resident_id and is_demo for update;
  if not found then raise exception 'Resident unavailable' using errcode='42501'; end if;
  if not public.has_permission('population.manage',r.village_id,r.neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=r.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  if p_event_type is null or p_event_type not in ('birth','death','move_in','move_out','correction') then raise exception 'Invalid event' using errcode='22023'; end if;
  if p_event_date is null or p_event_date>current_date or p_event_date<r.birth_date or char_length(note_text)>2000 then raise exception 'Invalid event details' using errcode='22023'; end if;
  new_status:=r.status;
  if p_event_type='death' and r.status='active' then new_status:='deceased';
  elsif p_event_type='move_out' and r.status='active' then new_status:='moved';
  elsif p_event_type='move_in' and r.status='moved' then new_status:='active';
  elsif p_event_type='birth' and r.status='active' and p_event_date=r.birth_date and not exists(select 1 from public.population_events pe where pe.resident_id=r.id and pe.event_type='birth') then new_status:='active';
  elsif p_event_type='correction' and char_length(note_text)>=5 then new_status:=r.status;
  else raise exception 'Invalid population status transition' using errcode='22023'; end if;
  update public.residents set status=new_status where id=r.id;
  insert into public.population_events(resident_id,village_id,neighborhood_id,event_type,event_date,note,recorded_by) values(r.id,r.village_id,r.neighborhood_id,p_event_type,p_event_date,note_text,auth.uid()) returning * into e;
  return e;
end;
$$;

-- Aggregate reports for authorized officials only. No anonymous population queries.
create function public.get_population_summary(p_village_id uuid,p_neighborhood_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.has_permission('reports.read',p_village_id,p_neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='42501'; end if;
  return jsonb_build_object(
    'is_demo',true,
    'total_residents',(select count(*) from public.residents r join public.neighborhoods n on n.id=r.neighborhood_id where r.village_id=p_village_id and r.status='active' and r.is_demo and n.active and (p_neighborhood_id is null or n.id=p_neighborhood_id or n.parent_id=p_neighborhood_id)),
    'total_households',(select count(*) from public.households h join public.neighborhoods n on n.id=h.neighborhood_id where h.village_id=p_village_id and h.active and h.is_demo and n.active and (p_neighborhood_id is null or n.id=p_neighborhood_id or n.parent_id=p_neighborhood_id)),
    'gender_distribution',(select coalesce(jsonb_object_agg(x.gender,x.total),'{}'::jsonb) from (select r.gender,count(*) as total from public.residents r join public.neighborhoods n on n.id=r.neighborhood_id where r.village_id=p_village_id and r.status='active' and r.is_demo and n.active and (p_neighborhood_id is null or n.id=p_neighborhood_id or n.parent_id=p_neighborhood_id) group by r.gender) x)
  );
end;
$$;

revoke all on function public.validate_demo_household(),public.validate_demo_resident(),public.record_population_event(uuid,text,date,text),public.get_population_summary(uuid,uuid) from public,anon,authenticated;
grant execute on function public.record_population_event(uuid,text,date,text),public.get_population_summary(uuid,uuid) to authenticated;

-- RT/RW accounts receive aggregate reporting only unless separately authorized.
-- No hard-delete privileges, public resident access or real identity records.
-- Protected audit logging and bulk import validation follow in later migrations.
commit;
