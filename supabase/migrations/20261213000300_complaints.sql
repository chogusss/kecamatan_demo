begin;

-- Smart Pengaduan Masyarakat: demo-only workflows and scoped access.

create table public.complaints (
  id uuid primary key default gen_random_uuid(),
  ticket_number text not null unique default ('DEMO-CMP-' || upper(replace(gen_random_uuid()::text,'-',''))),
  reporter_id uuid not null references public.profiles(id),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid,
  category text not null check(category in ('Jalan Rusak','Sampah','Drainase dan Banjir','Penerangan Jalan','Keamanan Lingkungan','Fasilitas Umum','Pelayanan','Permasalahan Sosial','Lainnya')),
  title text not null check(char_length(trim(title)) between 5 and 160),
  description text not null check(char_length(trim(description)) between 20 and 5000),
  location_description text check(char_length(location_description)<=500),
  latitude double precision check(latitude between -90 and 90),
  longitude double precision check(longitude between -180 and 180),
  priority text not null default 'normal' check(priority in ('low','normal','high','urgent')),
  status text not null default 'submitted' check(status in ('submitted','verified','in_progress','resolved','closed','needs_information','rejected','referred')),
  assigned_to uuid references public.profiles(id),
  resolution_note text check(char_length(resolution_note)<=3000),
  is_demo boolean not null default true check(is_demo),
  resolved_at timestamptz,
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id),
  check((latitude is null)=(longitude is null))
);

create index complaints_reporter_idx on public.complaints(reporter_id,created_at desc);
create index complaints_village_status_idx on public.complaints(village_id,status,created_at desc);
create index complaints_neighborhood_idx on public.complaints(neighborhood_id);
create index complaints_assignee_idx on public.complaints(assigned_to,status);

create table public.complaint_updates (
  id uuid primary key default gen_random_uuid(),
  complaint_id uuid not null references public.complaints(id),
  actor_id uuid not null references public.profiles(id),
  event_type text not null check(event_type in ('submitted','status_changed','information_added','assigned','priority_changed','note_added')),
  previous_status text,
  new_status text,
  note text not null default '' check(char_length(note)<=3000),
  created_at timestamptz not null default now()
);
create index complaint_updates_ticket_idx on public.complaint_updates(complaint_id,created_at);

create table public.complaint_attachments (
  id uuid primary key default gen_random_uuid(),
  complaint_id uuid not null references public.complaints(id),
  object_path text not null unique,
  original_name text not null check(char_length(original_name) between 1 and 255),
  mime_type text not null check(mime_type in ('image/jpeg','image/png','application/pdf')),
  size_bytes bigint not null check(size_bytes between 1 and 5242880),
  uploaded_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create trigger complaints_touch before update on public.complaints for each row execute function public.set_updated_at();

alter table public.complaints enable row level security;
alter table public.complaint_updates enable row level security;
alter table public.complaint_attachments enable row level security;

revoke all on public.complaints,public.complaint_updates,public.complaint_attachments from anon,authenticated;
grant select on public.complaints,public.complaint_updates to authenticated;

create policy complaints_read on public.complaints for select to authenticated using(
  public.is_active_user() and (reporter_id=auth.uid() or public.has_permission('complaints.read',village_id,neighborhood_id))
);
create policy complaint_updates_read on public.complaint_updates for select to authenticated using(
  exists(select 1 from public.complaints c where c.id=complaint_id)
);

-- All mutations use controlled RPC functions. Clients cannot set owner, scope or status directly.
create function public.submit_complaint(p_village_id uuid,p_category text,p_title text,p_description text,p_location_description text default null,p_latitude double precision default null,p_longitude double precision default null) returns public.complaints
language plpgsql security definer set search_path='' as $$
declare c public.complaints;
begin
  if not public.has_permission('complaints.submit') then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='22023'; end if;
  if p_category is null or p_category not in ('Jalan Rusak','Sampah','Drainase dan Banjir','Penerangan Jalan','Keamanan Lingkungan','Fasilitas Umum','Pelayanan','Permasalahan Sosial','Lainnya') then raise exception 'Invalid category' using errcode='22023'; end if;
  if p_title is null or p_description is null or char_length(trim(p_title)) not between 5 and 160 or char_length(trim(p_description)) not between 20 and 5000 then raise exception 'Invalid complaint content' using errcode='22023'; end if;
  if char_length(coalesce(p_location_description,''))>500 then raise exception 'Invalid location description' using errcode='22023'; end if;
  if (p_latitude is null)<>(p_longitude is null) or (p_latitude is not null and (p_latitude not between -90 and 90 or p_longitude not between -180 and 180)) then raise exception 'Invalid coordinates' using errcode='22023'; end if;
  insert into public.complaints(reporter_id,village_id,category,title,description,location_description,latitude,longitude)
  values(auth.uid(),p_village_id,p_category,trim(p_title),trim(p_description),nullif(trim(p_location_description),''),p_latitude,p_longitude) returning * into c;
  insert into public.complaint_updates(complaint_id,actor_id,event_type,new_status,note) values(c.id,auth.uid(),'submitted','submitted','Pengaduan simulasi diterima');
  return c;
end;
$$;

create function public.transition_complaint(p_complaint_id uuid,p_next_status text,p_note text default '') returns public.complaints
language plpgsql security definer set search_path='' as $$
declare c public.complaints; old_status text; allowed boolean:=false; note_text text:=trim(coalesce(p_note,''));
begin
  select * into c from public.complaints where id=p_complaint_id and is_demo for update;
  if not found or not public.is_active_user() then raise exception 'Complaint unavailable' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=c.village_id and v.active and v.is_demo) then raise exception 'Demo workflow disabled' using errcode='42501'; end if;
  old_status:=c.status;
  if c.reporter_id=auth.uid() and public.has_permission('complaints.submit') and old_status='resolved' and p_next_status='closed' then allowed:=true;
  elsif public.has_permission('complaints.manage',c.village_id,c.neighborhood_id) then
    allowed:=case
      when old_status='submitted' then p_next_status in ('verified','needs_information','rejected','referred')
      when old_status='verified' then p_next_status in ('in_progress','needs_information','referred')
      when old_status='in_progress' then p_next_status in ('resolved','needs_information','referred')
      when old_status='resolved' then p_next_status in ('closed','in_progress')
      else false end;
  end if;
  if allowed is not true then raise exception 'Transition denied' using errcode='42501'; end if;
  if char_length(note_text)>3000 or (p_next_status in ('resolved','needs_information','rejected','referred') and char_length(note_text)<5) then raise exception 'Valid follow-up note required' using errcode='22023'; end if;
  update public.complaints set status=p_next_status,
    resolution_note=case when p_next_status='resolved' then note_text when p_next_status='closed' then resolution_note else null end,
    resolved_at=case when p_next_status='resolved' then now() when p_next_status='closed' then resolved_at else null end,
    closed_at=case when p_next_status='closed' then now() else null end
  where id=c.id returning * into c;
  insert into public.complaint_updates(complaint_id,actor_id,event_type,previous_status,new_status,note) values(c.id,auth.uid(),'status_changed',old_status,p_next_status,note_text);
  return c;
end;
$$;

create function public.add_complaint_information(p_complaint_id uuid,p_information text) returns public.complaints
language plpgsql security definer set search_path='' as $$
declare c public.complaints;
begin
  if not public.has_permission('complaints.submit') then raise exception 'Access denied' using errcode='42501'; end if;
  if p_information is null or char_length(trim(p_information)) not between 10 and 3000 then raise exception 'Invalid additional information' using errcode='22023'; end if;
  select * into c from public.complaints where id=p_complaint_id and reporter_id=auth.uid() and is_demo for update;
  if not found then raise exception 'Complaint unavailable' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=c.village_id and v.active and v.is_demo) then raise exception 'Demo workflow disabled' using errcode='42501'; end if;
  if c.status<>'needs_information' then raise exception 'Complaint does not require information' using errcode='22023'; end if;
  update public.complaints set status='submitted' where id=c.id returning * into c;
  insert into public.complaint_updates(complaint_id,actor_id,event_type,previous_status,new_status,note) values(c.id,auth.uid(),'information_added','needs_information','submitted',trim(p_information));
  return c;
end;
$$;

create function public.manage_complaint_assignment(p_complaint_id uuid,p_assigned_to uuid,p_priority text,p_note text default '') returns public.complaints
language plpgsql security definer set search_path='' as $$
declare c public.complaints; old_assignee uuid; old_priority text; note_text text:=trim(coalesce(p_note,''));
begin
  select * into c from public.complaints where id=p_complaint_id and is_demo for update;
  if not found then raise exception 'Complaint unavailable' using errcode='42501'; end if;
  if not public.has_permission('complaints.manage',c.village_id,c.neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=c.village_id and v.active and v.is_demo) then raise exception 'Demo workflow disabled' using errcode='42501'; end if;
  if c.status in ('resolved','closed','rejected','referred') then raise exception 'Complaint no longer active' using errcode='22023'; end if;
  if p_priority is null or p_priority not in ('low','normal','high','urgent') or char_length(note_text)>3000 then raise exception 'Invalid assignment' using errcode='22023'; end if;
  if p_assigned_to is not null and not exists(
    select 1 from public.user_roles ur join public.profiles p on p.id=ur.user_id join public.role_permissions rp on rp.role_code=ur.role_code
    where ur.user_id=p_assigned_to and p.active and ur.village_id=c.village_id and ur.neighborhood_id is null and rp.permission_code='complaints.manage'
  ) then raise exception 'Assignee is not authorized in this village' using errcode='42501'; end if;
  old_assignee:=c.assigned_to; old_priority:=c.priority;
  update public.complaints set assigned_to=p_assigned_to,priority=p_priority where id=c.id returning * into c;
  if old_assignee is distinct from p_assigned_to then insert into public.complaint_updates(complaint_id,actor_id,event_type,note) values(c.id,auth.uid(),'assigned','Penanggung jawab diperbarui. '||left(note_text,2900)); end if;
  if old_priority is distinct from p_priority then insert into public.complaint_updates(complaint_id,actor_id,event_type,note) values(c.id,auth.uid(),'priority_changed','Prioritas: '||old_priority||' -> '||p_priority); end if;
  return c;
end;
$$;

revoke all on function public.submit_complaint(uuid,text,text,text,text,double precision,double precision),public.transition_complaint(uuid,text,text),public.add_complaint_information(uuid,text),public.manage_complaint_assignment(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.submit_complaint(uuid,text,text,text,text,double precision,double precision),public.transition_complaint(uuid,text,text),public.add_complaint_information(uuid,text),public.manage_complaint_assignment(uuid,uuid,text,text) to authenticated;

-- Attachments remain inaccessible until private storage and validation are implemented.
-- No public access to reporter identities, raw coordinates or individual complaints.
-- Referrals record a workflow status only and do not transmit data to external agencies.
commit;
