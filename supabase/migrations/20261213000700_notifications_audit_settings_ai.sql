begin;

-- In-app notifications, protected audit logs and controlled system configuration.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  village_id uuid references public.villages(id),
  event_key text not null unique,
  category text not null check(category in ('service','complaint','announcement','system')),
  title text not null check(char_length(title) between 1 and 160),
  message text not null check(char_length(message)<=1000),
  action_path text check(action_path is null or action_path ~ '^/app(/|$)'),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id,created_at desc);
create index notifications_unread_idx on public.notifications(user_id,created_at desc) where read_at is null;

create table public.notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade default auth.uid(),
  announcements_enabled boolean not null default true,
  email_enabled boolean not null default false check(not email_enabled),
  web_push_enabled boolean not null default false check(not web_push_enabled),
  whatsapp_enabled boolean not null default false check(not whatsapp_enabled),
  updated_at timestamptz not null default now()
);
create trigger notification_preferences_touch before update on public.notification_preferences for each row execute function public.set_updated_at();

create table public.satisfaction_surveys (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.service_requests(id),
  user_id uuid not null references public.profiles(id),
  village_id uuid not null references public.villages(id),
  rating integer not null check(rating between 1 and 5),
  feedback text not null default '' check(char_length(feedback)<=1000),
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now()
);
create index satisfaction_scope_idx on public.satisfaction_surveys(village_id,created_at desc);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid,
  village_id uuid references public.villages(id),
  neighborhood_id uuid,
  entity_type text not null,
  entity_id text not null,
  action text not null check(action in ('INSERT','UPDATE','DELETE')),
  changed_fields text[] not null default '{}',
  created_at timestamptz not null default now()
);
create index audit_logs_scope_idx on public.audit_logs(village_id,created_at desc);
create index audit_logs_actor_idx on public.audit_logs(actor_id,created_at desc);
create index audit_logs_entity_idx on public.audit_logs(entity_type,entity_id,created_at desc);

create table public.system_settings (
  key text primary key,
  value jsonb not null,
  description text not null default '',
  updated_at timestamptz not null default now(),
  check(key in ('portal_name','maintenance_message','demo_banner_enabled','default_timezone')),
  check(octet_length(value::text)<=2000)
);
insert into public.system_settings(key,value,description) values
('portal_name',to_jsonb('Pamulang Digital'::text),'Nama portal simulasi'),
('maintenance_message',to_jsonb(''::text),'Pesan pemeliharaan sistem'),
('demo_banner_enabled','true'::jsonb,'Label simulasi wajib aktif'),
('default_timezone',to_jsonb('Asia/Jakarta'::text),'Zona waktu portal');
create trigger system_settings_touch before update on public.system_settings for each row execute function public.set_updated_at();

create table public.ai_knowledge_base (
  id uuid primary key default gen_random_uuid(),
  village_id uuid references public.villages(id),
  title text not null check(char_length(trim(title)) between 2 and 200),
  category text not null default 'Informasi umum' check(char_length(category)<=120),
  content text not null check(char_length(trim(content)) between 10 and 50000),
  source_url text not null check(source_url ~ '^https://' and char_length(source_url)<=2000),
  source_date date,
  status text not null default 'draft' check(status in ('draft','in_review','approved','archived')),
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(status<>'approved' or (reviewed_by is not null and reviewed_at is not null))
);
create index ai_knowledge_status_idx on public.ai_knowledge_base(village_id,status);
create trigger ai_knowledge_touch before update on public.ai_knowledge_base for each row execute function public.set_updated_at();

alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.satisfaction_surveys enable row level security;
alter table public.audit_logs enable row level security;
alter table public.system_settings enable row level security;
alter table public.ai_knowledge_base enable row level security;
revoke all on public.notifications,public.notification_preferences,public.satisfaction_surveys,public.audit_logs,public.system_settings,public.ai_knowledge_base from anon,authenticated;
grant select on public.notifications,public.notification_preferences,public.satisfaction_surveys,public.audit_logs,public.system_settings,public.ai_knowledge_base to authenticated;
grant insert(announcements_enabled),update(announcements_enabled) on public.notification_preferences to authenticated;

create policy notifications_read_own on public.notifications for select to authenticated using(user_id=auth.uid() and public.is_active_user());
create policy notification_preferences_read_own on public.notification_preferences for select to authenticated using(user_id=auth.uid() and public.is_active_user());
create policy notification_preferences_insert_own on public.notification_preferences for insert to authenticated with check(user_id=auth.uid() and public.is_active_user());
create policy notification_preferences_update_own on public.notification_preferences for update to authenticated using(user_id=auth.uid() and public.is_active_user()) with check(user_id=auth.uid() and public.is_active_user());
create policy surveys_read_own on public.satisfaction_surveys for select to authenticated using(user_id=auth.uid() and public.is_active_user());
create policy audit_logs_read on public.audit_logs for select to authenticated using(public.has_permission('audit.read',village_id,neighborhood_id));
create policy system_settings_read on public.system_settings for select to authenticated using(public.has_permission('settings.manage',null,null));
create policy ai_knowledge_read on public.ai_knowledge_base for select to authenticated using(public.has_permission('ai.manage',null,null));

-- Notifications are created from persisted workflow events, not arbitrary client input.
create function public.notify_service_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare r public.service_requests; status_label text;
begin
  select * into r from public.service_requests where id=new.request_id;
  if not found then return new; end if;
  status_label:=case new.new_status when 'submitted' then 'Diajukan' when 'in_review' then 'Dalam pemeriksaan' when 'needs_revision' then 'Perlu revisi' when 'verified' then 'Terverifikasi' when 'approved' then 'Disetujui' when 'rejected' then 'Ditolak' when 'completed' then 'Selesai' when 'cancelled' then 'Dibatalkan' else 'Diperbarui' end;
  insert into public.notifications(user_id,village_id,event_key,category,title,message,action_path)
  values(r.applicant_id,r.village_id,'service:'||new.id::text,'service','Status permohonan simulasi','Status terbaru: '||status_label||'. Buka dashboard untuk melihat rincian.','/app/layanan/'||r.id::text)
  on conflict(event_key) do nothing;
  return new;
end;
$$;
create trigger notify_service_history after insert on public.service_status_history for each row execute function public.notify_service_event();

create function public.notify_complaint_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare c public.complaints; status_label text;
begin
  if new.new_status is null then return new; end if;
  select * into c from public.complaints where id=new.complaint_id;
  if not found then return new; end if;
  status_label:=case new.new_status when 'submitted' then 'Diajukan' when 'verified' then 'Terverifikasi' when 'in_progress' then 'Dalam penanganan' when 'resolved' then 'Diselesaikan' when 'closed' then 'Ditutup' when 'needs_information' then 'Perlu informasi tambahan' when 'rejected' then 'Ditolak' when 'referred' then 'Dirujuk' else 'Diperbarui' end;
  insert into public.notifications(user_id,village_id,event_key,category,title,message,action_path)
  values(c.reporter_id,c.village_id,'complaint:'||new.id::text,'complaint','Status pengaduan simulasi','Status terbaru: '||status_label||'. Buka dashboard untuk melihat rincian.','/app/pengaduan')
  on conflict(event_key) do nothing;
  return new;
end;
$$;
create trigger notify_complaint_updates after insert on public.complaint_updates for each row execute function public.notify_complaint_event();

create function public.mark_notifications_read(p_notification_id uuid default null) returns integer
language plpgsql security definer set search_path='' as $$
declare affected integer;
begin
  if not public.is_active_user() then raise exception 'Access denied' using errcode='42501'; end if;
  update public.notifications set read_at=now() where user_id=auth.uid() and read_at is null and (p_notification_id is null or id=p_notification_id);
  get diagnostics affected=row_count;
  return affected;
end;
$$;

create function public.save_notification_preferences(p_announcements_enabled boolean) returns public.notification_preferences
language plpgsql security definer set search_path='' as $$
declare p public.notification_preferences;
begin
  if not public.is_active_user() then raise exception 'Access denied' using errcode='42501'; end if;
  if p_announcements_enabled is null then raise exception 'Invalid preference' using errcode='22023'; end if;
  insert into public.notification_preferences(user_id,announcements_enabled) values(auth.uid(),p_announcements_enabled)
  on conflict(user_id) do update set announcements_enabled=excluded.announcements_enabled returning * into p;
  return p;
end;
$$;

create function public.submit_satisfaction_survey(p_request_id uuid,p_rating integer,p_feedback text default '') returns public.satisfaction_surveys
language plpgsql security definer set search_path='' as $$
declare r public.service_requests; s public.satisfaction_surveys;
begin
  if not public.has_permission('services.submit') then raise exception 'Access denied' using errcode='42501'; end if;
  if p_rating is null or p_rating not between 1 and 5 or char_length(coalesce(p_feedback,''))>1000 then raise exception 'Invalid survey' using errcode='22023'; end if;
  select * into r from public.service_requests where id=p_request_id and applicant_id=auth.uid() and status='completed' and is_demo for update;
  if not found then raise exception 'Completed service unavailable' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=r.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  insert into public.satisfaction_surveys(request_id,user_id,village_id,rating,feedback) values(r.id,auth.uid(),r.village_id,p_rating,trim(coalesce(p_feedback,''))) returning * into s;
  return s;
end;
$$;

-- Audit records metadata only. Do not log passwords, document contents or personal field values.
create function public.capture_audit_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare old_row jsonb:='{}'::jsonb; new_row jsonb:='{}'::jsonb; target_row jsonb; fields text[]; target_village uuid; target_neighborhood uuid; target_id text;
begin
  if tg_op in ('UPDATE','DELETE') then old_row:=to_jsonb(old); end if;
  if tg_op in ('INSERT','UPDATE') then new_row:=to_jsonb(new); end if;
  target_row:=case when tg_op='DELETE' then old_row else new_row end;
  target_village:=nullif(target_row->>'village_id','')::uuid;
  target_neighborhood:=nullif(target_row->>'neighborhood_id','')::uuid;
  if tg_table_name='villages' then target_village:=(target_row->>'id')::uuid; end if;
  if tg_table_name='neighborhoods' then target_neighborhood:=(target_row->>'id')::uuid; end if;
  target_id:=coalesce(target_row->>'id',target_row->>'key',target_row->>'code',target_row->>'user_id',target_row->>'role_code','unknown');
  select coalesce(array_agg(k order by k),'{}'::text[]) into fields from jsonb_object_keys(old_row||new_row) as keys(k) where old_row->k is distinct from new_row->k and k not in ('updated_at','created_at');
  if tg_op='UPDATE' and cardinality(fields)=0 then return new; end if;
  insert into public.audit_logs(actor_id,village_id,neighborhood_id,entity_type,entity_id,action,changed_fields) values(auth.uid(),target_village,target_neighborhood,tg_table_name,target_id,tg_op,fields);
  if tg_op='DELETE' then return old; end if;
  return new;
end;
$$;

-- The browser cannot insert, update or delete audit records.
do $$
declare t text;
begin
  foreach t in array array['profiles','roles','permissions','role_permissions','user_roles','villages','neighborhoods','neighborhood_members','service_types','service_requirements','service_requests','service_approvals','letter_templates','issued_documents','queues','complaints','households','residents','population_events','cms_entries','media_library','budgets','budget_realizations','development_projects','project_updates','businesses','business_products','map_layers','public_facilities','system_settings','ai_knowledge_base','satisfaction_surveys']
  loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.capture_audit_event()',t||'_audit',t);
  end loop;
end;
$$;

create function public.update_system_setting(p_key text,p_value jsonb) returns public.system_settings
language plpgsql security definer set search_path='' as $$
declare s public.system_settings;
begin
  if not public.has_permission('settings.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if p_key not in ('portal_name','maintenance_message') or p_value is null or jsonb_typeof(p_value)<>'string' or char_length(p_value #>> '{}')>300 or (p_key='portal_name' and char_length(trim(p_value #>> '{}'))<2) then raise exception 'Invalid or immutable system setting' using errcode='22023'; end if;
  update public.system_settings set value=p_value where key=p_key returning * into s;
  if not found then raise exception 'Setting unavailable' using errcode='22023'; end if;
  return s;
end;
$$;

create function public.save_ai_knowledge(p_id uuid,p_village_id uuid,p_title text,p_category text,p_content text,p_source_url text,p_source_date date default null) returns public.ai_knowledge_base
language plpgsql security definer set search_path='' as $$
declare k public.ai_knowledge_base;
begin
  if not public.has_permission('ai.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if p_village_id is not null and not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='42501'; end if;
  if p_id is null then
    insert into public.ai_knowledge_base(village_id,title,category,content,source_url,source_date) values(p_village_id,trim(p_title),p_category,trim(p_content),p_source_url,p_source_date) returning * into k;
  else
    update public.ai_knowledge_base set title=trim(p_title),category=p_category,content=trim(p_content),source_url=p_source_url,source_date=p_source_date where id=p_id and village_id is not distinct from p_village_id and status='draft' and is_demo returning * into k;
    if not found then raise exception 'Editable knowledge entry unavailable' using errcode='42501'; end if;
  end if;
  return k;
end;
$$;

create function public.review_ai_knowledge(p_id uuid,p_next_status text) returns public.ai_knowledge_base
language plpgsql security definer set search_path='' as $$
declare k public.ai_knowledge_base; allowed boolean;
begin
  if not public.has_permission('ai.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  select * into k from public.ai_knowledge_base where id=p_id and is_demo for update;
  if not found then raise exception 'Knowledge entry unavailable' using errcode='42501'; end if;
  if k.village_id is not null and not exists(select 1 from public.villages v where v.id=k.village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='42501'; end if;
  allowed:=case when k.status='draft' then p_next_status='in_review' when k.status='in_review' then p_next_status in ('approved','draft') when k.status='approved' then p_next_status='archived' when k.status='archived' then p_next_status='draft' else false end;
  if not coalesce(allowed,false) then raise exception 'Invalid review transition' using errcode='22023'; end if;
  update public.ai_knowledge_base set status=p_next_status,reviewed_by=case when p_next_status='approved' then auth.uid() else null end,reviewed_at=case when p_next_status='approved' then now() else null end where id=k.id returning * into k;
  return k;
end;
$$;

revoke all on function public.notify_service_event(),public.notify_complaint_event(),public.capture_audit_event(),public.mark_notifications_read(uuid),public.save_notification_preferences(boolean),public.submit_satisfaction_survey(uuid,integer,text),public.update_system_setting(text,jsonb),public.save_ai_knowledge(uuid,uuid,text,text,text,text,date),public.review_ai_knowledge(uuid,text) from public,anon,authenticated;
grant execute on function public.mark_notifications_read(uuid),public.save_notification_preferences(boolean),public.submit_satisfaction_survey(uuid,integer,text),public.update_system_setting(text,jsonb),public.save_ai_knowledge(uuid,uuid,text,text,text,text,date),public.review_ai_knowledge(uuid,text) to authenticated;

-- External notification channels, provider credentials and AI inference are not enabled.
-- Transactional workflow notifications remain available regardless of announcement preferences.
-- Audit retention, administrative role provisioning and database tests require later setup.
commit;
