begin;

-- Smart Pelayanan Masyarakat. Demo workflows only until official SOP approval.

create table public.service_types (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  slug text not null check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check(char_length(name) between 1 and 160),
  category text not null check(category in ('Administrasi','Kependudukan','Domisili','Sosial','Usaha','Umum')),
  description text not null default '' check(char_length(description)<=5000),
  procedure_text text not null default '' check(char_length(procedure_text)<=10000),
  sla_days integer check(sla_days between 1 and 365),
  fee_rupiah bigint check(fee_rupiah>=0),
  external_url text check(external_url is null or external_url ~ '^https://'),
  active boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(village_id,slug),
  unique(id,village_id)
);

create table public.service_requirements (
  id uuid primary key default gen_random_uuid(),
  service_type_id uuid not null references public.service_types(id),
  name text not null check(char_length(name) between 1 and 160),
  description text not null default '' check(char_length(description)<=2000),
  required boolean not null default true,
  sort_order integer not null default 0 check(sort_order>=0),
  created_at timestamptz not null default now()
);

create table public.service_requests (
  id uuid primary key default gen_random_uuid(),
  ticket_number text not null unique default ('DEMO-SRV-' || upper(replace(gen_random_uuid()::text,'-',''))),
  applicant_id uuid not null references public.profiles(id),
  village_id uuid not null references public.villages(id),
  neighborhood_id uuid,
  service_type_id uuid not null,
  purpose text not null check(char_length(trim(purpose)) between 10 and 2000),
  status text not null default 'submitted' check(status in ('submitted','in_review','needs_revision','verified','approved','rejected','completed','cancelled')),
  revision_note text,
  is_demo boolean not null default true check(is_demo),
  submitted_at timestamptz not null default now(),
  due_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(service_type_id,village_id) references public.service_types(id,village_id),
  foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id)
);

create index service_requests_applicant_idx on public.service_requests(applicant_id,created_at desc);
create index service_requests_village_status_idx on public.service_requests(village_id,status,created_at desc);
create index service_requests_neighborhood_idx on public.service_requests(neighborhood_id);
create index service_requirements_type_idx on public.service_requirements(service_type_id,sort_order);

create table public.service_status_history (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.service_requests(id),
  actor_id uuid not null references public.profiles(id),
  previous_status text,
  new_status text not null,
  note text not null default '' check(char_length(note)<=2000),
  created_at timestamptz not null default now()
);
create index service_history_request_idx on public.service_status_history(request_id,created_at);

create table public.service_approvals (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.service_requests(id),
  approver_id uuid not null references public.profiles(id),
  decision text not null check(decision in ('approved','rejected')),
  note text not null check(char_length(trim(note)) between 1 and 2000),
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  unique(request_id)
);

create table public.letter_templates (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  service_type_id uuid not null,
  title text not null check(char_length(title) between 1 and 160),
  body text not null check(char_length(body)<=30000),
  version integer not null default 1 check(version>0),
  active boolean not null default false,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key(service_type_id,village_id) references public.service_types(id,village_id),
  unique(service_type_id,version)
);

create table public.service_documents (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.service_requests(id),
  requirement_id uuid references public.service_requirements(id),
  object_path text not null unique,
  original_name text not null check(char_length(original_name) between 1 and 255),
  mime_type text not null check(mime_type in ('application/pdf','image/jpeg','image/png')),
  size_bytes bigint not null check(size_bytes between 1 and 5242880),
  uploaded_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.issued_documents (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.service_requests(id),
  official_reference text not null unique,
  issued_at timestamptz not null,
  verification_token_hash text not null unique,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.queues (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  request_id uuid not null unique references public.service_requests(id),
  queue_date date not null,
  queue_number integer not null check(queue_number>0),
  status text not null default 'waiting' check(status in ('waiting','called','served','cancelled')),
  created_at timestamptz not null default now(),
  unique(village_id,queue_date,queue_number)
);

create trigger service_types_touch before update on public.service_types for each row execute function public.set_updated_at();
create trigger service_requests_touch before update on public.service_requests for each row execute function public.set_updated_at();
create trigger letter_templates_touch before update on public.letter_templates for each row execute function public.set_updated_at();

alter table public.service_types enable row level security;
alter table public.service_requirements enable row level security;
alter table public.service_requests enable row level security;
alter table public.service_status_history enable row level security;
alter table public.service_approvals enable row level security;
alter table public.letter_templates enable row level security;
alter table public.service_documents enable row level security;
alter table public.issued_documents enable row level security;
alter table public.queues enable row level security;

revoke all on public.service_types,public.service_requirements,public.service_requests,public.service_status_history,public.service_approvals,public.letter_templates,public.service_documents,public.issued_documents,public.queues from anon,authenticated;
grant select on public.service_types,public.service_requirements to anon,authenticated;
grant select on public.service_requests,public.service_status_history,public.service_approvals,public.letter_templates,public.queues to authenticated;
grant insert(village_id,slug,name,category,description,procedure_text,sla_days,fee_rupiah,external_url,active) on public.service_types to authenticated;
grant update(slug,name,category,description,procedure_text,sla_days,fee_rupiah,external_url,active) on public.service_types to authenticated;
grant insert(service_type_id,name,description,required,sort_order),update(name,description,required,sort_order) on public.service_requirements to authenticated;
grant insert(village_id,service_type_id,title,body,version,active),update(title,body,active) on public.letter_templates to authenticated;

create policy service_types_public_read on public.service_types for select to anon,authenticated using(active and is_demo and exists(select 1 from public.villages v where v.id=village_id and v.active and v.is_demo));
create policy service_types_staff_read on public.service_types for select to authenticated using(public.has_permission('services.manage',village_id));
create policy service_types_staff_insert on public.service_types for insert to authenticated with check(public.has_permission('services.manage',village_id) and is_demo and exists(select 1 from public.villages v where v.id=village_id and v.active and v.is_demo));
create policy service_types_staff_update on public.service_types for update to authenticated using(public.has_permission('services.manage',village_id)) with check(public.has_permission('services.manage',village_id) and is_demo);

create policy service_requirements_public_read on public.service_requirements for select to anon,authenticated using(exists(select 1 from public.service_types t where t.id=service_type_id and t.active and t.is_demo));
create policy service_requirements_staff_read on public.service_requirements for select to authenticated using(exists(select 1 from public.service_types t where t.id=service_type_id and public.has_permission('services.manage',t.village_id)));
create policy service_requirements_staff_insert on public.service_requirements for insert to authenticated with check(exists(select 1 from public.service_types t where t.id=service_type_id and public.has_permission('services.manage',t.village_id)));
create policy service_requirements_staff_update on public.service_requirements for update to authenticated using(exists(select 1 from public.service_types t where t.id=service_type_id and public.has_permission('services.manage',t.village_id))) with check(exists(select 1 from public.service_types t where t.id=service_type_id and public.has_permission('services.manage',t.village_id)));

create policy service_requests_read on public.service_requests for select to authenticated using(public.is_active_user() and (applicant_id=auth.uid() or public.has_permission('services.read',village_id,neighborhood_id)));
create policy service_history_read on public.service_status_history for select to authenticated using(exists(select 1 from public.service_requests r where r.id=request_id));
create policy service_approvals_read on public.service_approvals for select to authenticated using(exists(select 1 from public.service_requests r where r.id=request_id));
create policy service_queues_read on public.queues for select to authenticated using(exists(select 1 from public.service_requests r where r.id=request_id and r.village_id=queues.village_id));
create policy letter_templates_read on public.letter_templates for select to authenticated using(public.has_permission('services.manage',village_id));
create policy letter_templates_insert on public.letter_templates for insert to authenticated with check(public.has_permission('services.manage',village_id) and is_demo);
create policy letter_templates_update on public.letter_templates for update to authenticated using(public.has_permission('services.manage',village_id)) with check(public.has_permission('services.manage',village_id) and is_demo);

-- Request creation is atomic and never accepts caller-supplied applicant or status.
create function public.submit_service_request(p_service_type_id uuid,p_purpose text) returns public.service_requests
language plpgsql security definer set search_path='' as $$
declare t public.service_types; r public.service_requests;
begin
  if not public.has_permission('services.submit') then raise exception 'Access denied' using errcode='42501'; end if;
  if p_purpose is null or char_length(trim(p_purpose)) not between 10 and 2000 then raise exception 'Invalid request description' using errcode='22023'; end if;
  select st.* into t from public.service_types st join public.villages v on v.id=st.village_id where st.id=p_service_type_id and st.active and st.is_demo and v.active and v.is_demo;
  if not found then raise exception 'Demo service unavailable' using errcode='22023'; end if;
  insert into public.service_requests(applicant_id,village_id,service_type_id,purpose,due_at)
  values(auth.uid(),t.village_id,t.id,trim(p_purpose),case when t.sla_days is not null then now()+make_interval(days=>t.sla_days) end) returning * into r;
  insert into public.service_status_history(request_id,actor_id,new_status,note) values(r.id,auth.uid(),'submitted','Permohonan simulasi diterima');
  return r;
end;
$$;

create function public.revise_service_request(p_request_id uuid,p_purpose text) returns public.service_requests
language plpgsql security definer set search_path='' as $$
declare r public.service_requests;
begin
  if not public.has_permission('services.submit') then raise exception 'Access denied' using errcode='42501'; end if;
  if p_purpose is null or char_length(trim(p_purpose)) not between 10 and 2000 then raise exception 'Invalid request description' using errcode='22023'; end if;
  select * into r from public.service_requests where id=p_request_id and applicant_id=auth.uid() and is_demo for update;
  if not found then raise exception 'Request unavailable' using errcode='42501'; end if;
  if r.status<>'needs_revision' then raise exception 'Request is not awaiting revision' using errcode='22023'; end if;
  update public.service_requests set purpose=trim(p_purpose),status='submitted',revision_note=null where id=r.id returning * into r;
  insert into public.service_status_history(request_id,actor_id,previous_status,new_status,note) values(r.id,auth.uid(),'needs_revision','submitted','Revisi dikirim');
  return r;
end;
$$;

create function public.transition_service_request(p_request_id uuid,p_next_status text,p_note text default '') returns public.service_requests
language plpgsql security definer set search_path='' as $$
declare r public.service_requests; old_status text; required_permission text; allowed boolean:=false; note_text text:=trim(coalesce(p_note,''));
begin
  select * into r from public.service_requests where id=p_request_id and is_demo for update;
  if not found or not public.is_active_user() then raise exception 'Request unavailable' using errcode='42501'; end if;
  old_status:=r.status;
  if not exists(select 1 from public.villages v where v.id=r.village_id and v.active and v.is_demo) then raise exception 'Demo workflow disabled' using errcode='42501'; end if;
  if old_status='submitted' and p_next_status='cancelled' and r.applicant_id=auth.uid() and public.has_permission('services.submit') then
    allowed:=true;
  elsif old_status='submitted' and p_next_status='in_review' then required_permission:='services.verify';
  elsif old_status='in_review' and p_next_status in ('needs_revision','verified') then required_permission:='services.verify';
  elsif old_status='verified' and p_next_status in ('approved','rejected','needs_revision') then required_permission:='services.approve';
  elsif old_status='approved' and p_next_status='completed' then required_permission:='services.verify';
  end if;
  if required_permission is not null then allowed:=public.has_permission(required_permission,r.village_id,r.neighborhood_id); end if;
  if not allowed then raise exception 'Transition denied' using errcode='42501'; end if;
  if char_length(note_text)>2000 or (p_next_status in ('needs_revision','approved','rejected') and char_length(note_text)=0) then raise exception 'A valid decision or revision note is required' using errcode='22023'; end if;
  update public.service_requests set status=p_next_status,revision_note=case when p_next_status='needs_revision' then note_text else null end,completed_at=case when p_next_status='completed' then now() else null end where id=r.id returning * into r;
  insert into public.service_status_history(request_id,actor_id,previous_status,new_status,note) values(r.id,auth.uid(),old_status,p_next_status,note_text);
  if p_next_status in ('approved','rejected') then insert into public.service_approvals(request_id,approver_id,decision,note) values(r.id,auth.uid(),p_next_status,note_text); end if;
  return r;
end;
$$;

revoke all on function public.submit_service_request(uuid,text),public.revise_service_request(uuid,text),public.transition_service_request(uuid,text,text) from public,anon,authenticated;
grant execute on function public.submit_service_request(uuid,text),public.revise_service_request(uuid,text),public.transition_service_request(uuid,text,text) to authenticated;

-- No grants or public policies for official issuance and document storage yet.
-- The storage migration must authorize and validate uploads before enabling them.
-- Neighborhood assignment must use a verified server-side process, not user input.
commit;
