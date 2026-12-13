begin;

insert into public.permissions(code,description) values
('community.activities.manage','Mencatat kegiatan lingkungan sesuai penugasan'),
('community.reports.submit','Mengirim laporan berkala lingkungan'),
('community.reports.review','Meninjau laporan lingkungan sesuai wilayah');

insert into public.role_permissions(role_code,permission_code)
select r.role_code,p.code from (values ('rt_head'),('rw_head')) r(role_code) cross join public.permissions p where p.code in ('community.activities.manage','community.reports.submit','reports.export');

insert into public.role_permissions(role_code,permission_code)
select r.role_code,'community.reports.review' from (values ('village_admin'),('village_secretary'),('village_head')) r(role_code);

create table public.community_activities (
 id uuid primary key default gen_random_uuid(),
 village_id uuid not null references public.villages(id),
 neighborhood_id uuid not null,
 title text not null check(char_length(trim(title)) between 3 and 160),
 category text not null check(category in ('Kerja Bakti','Kesehatan','Keamanan','Sosial','Pendidikan','Musyawarah','Lingkungan','Lainnya')),
 activity_date date not null,
 location_label text not null default '' check(char_length(location_label)<=300),
 description text not null default '' check(char_length(description)<=5000),
 participant_count integer not null default 0 check(participant_count between 0 and 100000),
 status text not null default 'planned' check(status in ('planned','completed','cancelled')),
 created_by uuid not null references public.profiles(id),
 is_demo boolean not null default true check(is_demo),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id)
);

create table public.community_reports (
 id uuid primary key default gen_random_uuid(),
 village_id uuid not null references public.villages(id),
 neighborhood_id uuid not null,
 period_month date not null check(extract(day from period_month)=1),
 summary text not null check(char_length(trim(summary)) between 10 and 5000),
 issues text not null default '' check(char_length(issues)<=5000),
 recommendations text not null default '' check(char_length(recommendations)<=5000),
 status text not null default 'draft' check(status in ('draft','submitted','needs_revision','approved')),
 review_note text not null default '' check(char_length(review_note)<=3000),
 created_by uuid not null references public.profiles(id),
 reviewed_by uuid references public.profiles(id),
 submitted_at timestamptz,
 reviewed_at timestamptz,
 is_demo boolean not null default true check(is_demo),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 foreign key(neighborhood_id,village_id) references public.neighborhoods(id,village_id),
 unique(village_id,neighborhood_id,period_month)
);

create index community_activities_scope_idx on public.community_activities(village_id,neighborhood_id,activity_date desc);
create index community_reports_scope_idx on public.community_reports(village_id,neighborhood_id,period_month desc);

alter table public.community_activities enable row level security;
alter table public.community_reports enable row level security;
revoke all on public.community_activities,public.community_reports from anon,authenticated;
grant select on public.community_activities,public.community_reports to authenticated;

create policy community_activities_read on public.community_activities for select to authenticated using(is_demo and (public.has_permission('community.access',village_id,neighborhood_id) or public.has_permission('community.reports.review',village_id,neighborhood_id)));
create policy community_reports_read on public.community_reports for select to authenticated using(is_demo and (public.has_permission('community.access',village_id,neighborhood_id) or (status<>'draft' and public.has_permission('community.reports.review',village_id,neighborhood_id))));

create trigger community_activities_touch before update on public.community_activities for each row execute function public.set_updated_at();
create trigger community_reports_touch before update on public.community_reports for each row execute function public.set_updated_at();
create trigger community_activities_audit after insert or update or delete on public.community_activities for each row execute function public.capture_audit_event();
create trigger community_reports_audit after insert or update or delete on public.community_reports for each row execute function public.capture_audit_event();

create function public.save_community_activity(p_id uuid,p_village_id uuid,p_neighborhood_id uuid,p_title text,p_category text,p_activity_date date,p_location_label text,p_description text,p_participant_count integer,p_status text) returns public.community_activities
language plpgsql security definer set search_path='' as $$
declare a public.community_activities;
begin
 if not public.has_permission('community.activities.manage',p_village_id,p_neighborhood_id) or not exists(select 1 from public.villages v join public.neighborhoods n on n.village_id=v.id where v.id=p_village_id and n.id=p_neighborhood_id and v.active and v.is_demo and n.active) then raise exception 'Community scope denied' using errcode='42501'; end if;
 if p_status='completed' and p_activity_date>(now() at time zone 'Asia/Jakarta')::date then raise exception 'Future activity cannot be completed' using errcode='22023'; end if;
 if p_id is null then
  insert into public.community_activities(village_id,neighborhood_id,title,category,activity_date,location_label,description,participant_count,status,created_by) values(p_village_id,p_neighborhood_id,trim(p_title),p_category,p_activity_date,coalesce(trim(p_location_label),''),coalesce(trim(p_description),''),p_participant_count,p_status,auth.uid()) returning * into a;
 else
  update public.community_activities set title=trim(p_title),category=p_category,activity_date=p_activity_date,location_label=coalesce(trim(p_location_label),''),description=coalesce(trim(p_description),''),participant_count=p_participant_count,status=p_status where id=p_id and village_id=p_village_id and neighborhood_id=p_neighborhood_id and is_demo returning * into a;
  if not found then raise exception 'Activity unavailable' using errcode='42501'; end if;
 end if;
 return a;
end;
$$;

create function public.save_community_report(p_id uuid,p_village_id uuid,p_neighborhood_id uuid,p_period_month date,p_summary text,p_issues text,p_recommendations text) returns public.community_reports
language plpgsql security definer set search_path='' as $$
declare r public.community_reports;
begin
 if not public.has_permission('community.reports.submit',p_village_id,p_neighborhood_id) or not exists(select 1 from public.villages v join public.neighborhoods n on n.village_id=v.id where v.id=p_village_id and n.id=p_neighborhood_id and v.active and v.is_demo and n.active) then raise exception 'Community scope denied' using errcode='42501'; end if;
 if p_period_month>date_trunc('month',now() at time zone 'Asia/Jakarta')::date then raise exception 'Future reporting period' using errcode='22023'; end if;
 if p_id is null then
  insert into public.community_reports(village_id,neighborhood_id,period_month,summary,issues,recommendations,created_by) values(p_village_id,p_neighborhood_id,p_period_month,trim(p_summary),coalesce(trim(p_issues),''),coalesce(trim(p_recommendations),''),auth.uid()) returning * into r;
 else
  update public.community_reports set summary=trim(p_summary),issues=coalesce(trim(p_issues),''),recommendations=coalesce(trim(p_recommendations),'') where id=p_id and village_id=p_village_id and neighborhood_id=p_neighborhood_id and period_month=p_period_month and status in ('draft','needs_revision') and is_demo returning * into r;
  if not found then raise exception 'Editable report unavailable' using errcode='42501'; end if;
 end if;
 return r;
end;
$$;

create function public.transition_community_report(p_id uuid,p_next_status text,p_note text default '') returns public.community_reports
language plpgsql security definer set search_path='' as $$
declare r public.community_reports;
begin
 select * into r from public.community_reports where id=p_id and is_demo for update;
 if not found or not exists(select 1 from public.villages v join public.neighborhoods n on n.village_id=v.id where v.id=r.village_id and n.id=r.neighborhood_id and v.active and v.is_demo and n.active) then raise exception 'Report unavailable' using errcode='42501'; end if;
 if r.status in ('draft','needs_revision') and p_next_status='submitted' and public.has_permission('community.reports.submit',r.village_id,r.neighborhood_id) then
  update public.community_reports set status='submitted',submitted_at=now(),reviewed_by=null,reviewed_at=null where id=r.id returning * into r;
 elsif r.status='submitted' and p_next_status in ('approved','needs_revision') and public.has_permission('community.reports.review',r.village_id,r.neighborhood_id) and r.created_by<>auth.uid() then
  if char_length(trim(coalesce(p_note,'')))>3000 or (p_next_status='needs_revision' and char_length(trim(coalesce(p_note,'')))<5) then raise exception 'Valid review note required' using errcode='22023'; end if;
  update public.community_reports set status=p_next_status,review_note=trim(coalesce(p_note,'')),reviewed_by=auth.uid(),reviewed_at=now() where id=r.id returning * into r;
 else raise exception 'Report transition denied' using errcode='42501'; end if;
 return r;
end;
$$;

revoke all on function public.save_community_activity(uuid,uuid,uuid,text,text,date,text,text,integer,text),public.save_community_report(uuid,uuid,uuid,date,text,text,text),public.transition_community_report(uuid,text,text) from public,anon,authenticated;
grant execute on function public.save_community_activity(uuid,uuid,uuid,text,text,date,text,text,integer,text),public.save_community_report(uuid,uuid,uuid,date,text,text,text),public.transition_community_report(uuid,text,text) to authenticated;

commit;
