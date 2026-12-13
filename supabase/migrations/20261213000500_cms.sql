begin;

-- Unified content management with controlled publication and revision history.
create table public.cms_entries (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  kind text not null check(kind in ('news','announcement','event','gallery','banner','profile','faq','document','navigation')),
  slug text not null check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug)<=160),
  title text not null check(char_length(trim(title)) between 2 and 200),
  summary text not null default '' check(char_length(summary)<=1000),
  body text not null default '' check(char_length(body)<=100000),
  cover_url text check(cover_url is null or (cover_url ~ '^https://' and char_length(cover_url)<=2000)),
  seo_title text not null default '' check(char_length(seo_title)<=120),
  seo_description text not null default '' check(char_length(seo_description)<=320),
  metadata jsonb not null default '{}'::jsonb check(jsonb_typeof(metadata)='object' and octet_length(metadata::text)<=20000),
  status text not null default 'draft' check(status in ('draft','in_review','scheduled','published','archived')),
  publish_at timestamptz,
  published_at timestamptz,
  is_demo boolean not null default true check(is_demo),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(village_id,kind,slug),
  check(status<>'scheduled' or publish_at is not null),
  check(status<>'published' or published_at is not null)
);
create index cms_public_idx on public.cms_entries(village_id,kind,published_at desc) where status='published';
create index cms_schedule_idx on public.cms_entries(publish_at) where status='scheduled';
create index cms_management_idx on public.cms_entries(village_id,status,updated_at desc);

create table public.cms_revisions (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.cms_entries(id),
  village_id uuid not null references public.villages(id),
  actor_id uuid references public.profiles(id),
  action text not null check(action in ('created','updated','status_changed')),
  snapshot jsonb not null,
  created_at timestamptz not null default now()
);
create index cms_revisions_entry_idx on public.cms_revisions(entry_id,created_at desc);

create table public.media_library (
  id uuid primary key default gen_random_uuid(),
  village_id uuid not null references public.villages(id),
  title text not null check(char_length(trim(title)) between 2 and 200),
  alt_text text not null default '' check(char_length(alt_text)<=500),
  source_url text not null check(source_url ~ '^https://' and char_length(source_url)<=2000),
  media_type text not null check(media_type in ('image','video','document','other')),
  credit text not null default '' check(char_length(credit)<=300),
  active boolean not null default true,
  is_demo boolean not null default true check(is_demo),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index media_library_scope_idx on public.media_library(village_id,active,created_at desc);

create trigger cms_entries_touch before update on public.cms_entries for each row execute function public.set_updated_at();
create trigger media_library_touch before update on public.media_library for each row execute function public.set_updated_at();

create function public.capture_cms_revision() returns trigger
language plpgsql security definer set search_path='' as $$
declare revision_action text;
begin
  if tg_op='INSERT' then revision_action:='created';
  elsif old.status is distinct from new.status then revision_action:='status_changed';
  else revision_action:='updated'; end if;
  insert into public.cms_revisions(entry_id,village_id,actor_id,action,snapshot)
  values(new.id,new.village_id,auth.uid(),revision_action,to_jsonb(new));
  return new;
end;
$$;
create trigger cms_revision_capture after insert or update on public.cms_entries for each row execute function public.capture_cms_revision();

alter table public.cms_entries enable row level security;
alter table public.cms_revisions enable row level security;
alter table public.media_library enable row level security;
revoke all on public.cms_entries,public.cms_revisions,public.media_library from anon,authenticated;
grant select on public.cms_entries to anon,authenticated;
grant select on public.cms_revisions,public.media_library to authenticated;

create policy cms_public_read on public.cms_entries for select to anon,authenticated using(status='published' and published_at<=now() and is_demo and exists(select 1 from public.villages v where v.id=village_id and v.active and v.is_demo));
create policy cms_staff_read on public.cms_entries for select to authenticated using(is_demo and (public.has_permission('cms.manage',village_id,null) or public.has_permission('cms.publish',village_id,null)));
create policy cms_revision_staff_read on public.cms_revisions for select to authenticated using(public.has_permission('cms.manage',village_id,null) or public.has_permission('cms.publish',village_id,null));
create policy media_library_staff_read on public.media_library for select to authenticated using(is_demo and public.has_permission('cms.manage',village_id,null));

-- Only authorized staff may create or edit drafts. Published content cannot be silently modified.
create function public.save_cms_entry(p_id uuid,p_village_id uuid,p_kind text,p_slug text,p_title text,p_summary text,p_body text,p_cover_url text default null,p_seo_title text default '',p_seo_description text default '',p_metadata jsonb default '{}'::jsonb) returns public.cms_entries
language plpgsql security definer set search_path='' as $$
declare e public.cms_entries;
begin
  if not public.has_permission('cms.manage',p_village_id,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='42501'; end if;
  if p_kind is null or p_kind not in ('news','announcement','event','gallery','banner','profile','faq','document','navigation') then raise exception 'Invalid content type' using errcode='22023'; end if;
  if p_slug is null or p_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or char_length(p_slug)>160 then raise exception 'Invalid slug' using errcode='22023'; end if;
  if p_title is null or char_length(trim(p_title)) not between 2 and 200 then raise exception 'Invalid title' using errcode='22023'; end if;
  if p_metadata is null or jsonb_typeof(p_metadata)<>'object' then raise exception 'Invalid metadata' using errcode='22023'; end if;
  if p_cover_url is not null and p_cover_url !~ '^https://' then raise exception 'HTTPS media URL required' using errcode='22023'; end if;
  if p_id is null then
    insert into public.cms_entries(village_id,kind,slug,title,summary,body,cover_url,seo_title,seo_description,metadata)
    values(p_village_id,p_kind,p_slug,trim(p_title),coalesce(p_summary,''),coalesce(p_body,''),p_cover_url,coalesce(p_seo_title,''),coalesce(p_seo_description,''),p_metadata) returning * into e;
  else
    select * into e from public.cms_entries where id=p_id and village_id=p_village_id and is_demo for update;
    if not found then raise exception 'Content unavailable' using errcode='42501'; end if;
    if e.kind<>p_kind or e.status<>'draft' then raise exception 'Only drafts of the same content type can be edited' using errcode='22023'; end if;
    update public.cms_entries set slug=p_slug,title=trim(p_title),summary=coalesce(p_summary,''),body=coalesce(p_body,''),cover_url=p_cover_url,seo_title=coalesce(p_seo_title,''),seo_description=coalesce(p_seo_description,''),metadata=p_metadata where id=e.id returning * into e;
  end if;
  return e;
end;
$$;

create function public.transition_cms_entry(p_id uuid,p_next_status text,p_publish_at timestamptz default null) returns public.cms_entries
language plpgsql security definer set search_path='' as $$
declare e public.cms_entries; can_manage boolean; can_publish boolean; allowed boolean:=false;
begin
  select * into e from public.cms_entries where id=p_id and is_demo for update;
  if not found then raise exception 'Content unavailable' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=e.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  can_manage:=public.has_permission('cms.manage',e.village_id,null);
  can_publish:=public.has_permission('cms.publish',e.village_id,null);
  if e.status='draft' and p_next_status='in_review' then allowed:=can_manage;
  elsif e.status='in_review' and p_next_status='draft' then allowed:=can_manage or can_publish;
  elsif e.status='in_review' and p_next_status in ('scheduled','published') then allowed:=can_publish;
  elsif e.status='scheduled' and p_next_status='draft' then allowed:=can_publish;
  elsif e.status='scheduled' and p_next_status='published' then allowed:=can_publish and e.publish_at<=now();
  elsif e.status='published' and p_next_status='archived' then allowed:=can_publish;
  elsif e.status='archived' and p_next_status='draft' then allowed:=can_publish;
  end if;
  if not coalesce(allowed,false) then raise exception 'Publication transition denied' using errcode='42501'; end if;
  if p_next_status='scheduled' and (p_publish_at is null or p_publish_at<=now()) then raise exception 'A future publication date is required' using errcode='22023'; end if;
  update public.cms_entries set status=p_next_status,publish_at=case when p_next_status='scheduled' then p_publish_at else null end,published_at=case when p_next_status='published' then now() when p_next_status='archived' then published_at else null end where id=e.id returning * into e;
  return e;
end;
$$;

-- A trusted scheduler may publish reviewed content at its scheduled time.
-- This function is never executable by a browser session.
create function public.publish_due_cms_entries() returns integer
language plpgsql security definer set search_path='' as $$
declare published_count integer;
begin
  update public.cms_entries e set status='published',published_at=now(),publish_at=null where e.status='scheduled' and e.publish_at<=now() and e.is_demo and exists(select 1 from public.villages v where v.id=e.village_id and v.active and v.is_demo);
  get diagnostics published_count = row_count;
  return published_count;
end;
$$;

create function public.save_cms_media(p_id uuid,p_village_id uuid,p_title text,p_source_url text,p_media_type text,p_alt_text text default '',p_credit text default '',p_active boolean default true) returns public.media_library
language plpgsql security definer set search_path='' as $$
declare m public.media_library;
begin
  if not public.has_permission('cms.manage',p_village_id,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='42501'; end if;
  if p_id is null then
    insert into public.media_library(village_id,title,source_url,media_type,alt_text,credit,active,created_by) values(p_village_id,trim(p_title),p_source_url,p_media_type,coalesce(p_alt_text,''),coalesce(p_credit,''),coalesce(p_active,true),auth.uid()) returning * into m;
  else
    update public.media_library set title=trim(p_title),source_url=p_source_url,media_type=p_media_type,alt_text=coalesce(p_alt_text,''),credit=coalesce(p_credit,''),active=coalesce(p_active,true) where id=p_id and village_id=p_village_id and is_demo returning * into m;
    if not found then raise exception 'Media unavailable' using errcode='42501'; end if;
  end if;
  return m;
end;
$$;

-- Compatibility views share the underlying RLS policies.
create view public.news with(security_invoker=true) as select * from public.cms_entries where kind='news';
create view public.announcements with(security_invoker=true) as select * from public.cms_entries where kind='announcement';
create view public.events with(security_invoker=true) as select * from public.cms_entries where kind='event';
create view public.public_documents with(security_invoker=true) as select * from public.cms_entries where kind='document';
revoke all on public.news,public.announcements,public.events,public.public_documents from anon,authenticated;
grant select on public.news,public.announcements,public.events,public.public_documents to anon,authenticated;

revoke all on function public.capture_cms_revision(),public.save_cms_entry(uuid,uuid,text,text,text,text,text,text,text,text,jsonb),public.transition_cms_entry(uuid,text,timestamptz),public.publish_due_cms_entries(),public.save_cms_media(uuid,uuid,text,text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.save_cms_entry(uuid,uuid,text,text,text,text,text,text,text,text,jsonb),public.transition_cms_entry(uuid,text,timestamptz),public.save_cms_media(uuid,uuid,text,text,text,text,text,boolean) to authenticated;
grant execute on function public.publish_due_cms_entries() to service_role;

-- Render content as escaped text until a reviewed HTML sanitizer is introduced.
-- Never include personal citizen information in published content or metadata.
-- Media uploads and automated scheduling require separate infrastructure configuration.
commit;
