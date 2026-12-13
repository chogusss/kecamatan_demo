begin;

create index if not exists analytics_services_scope_idx on public.service_requests(village_id,neighborhood_id,submitted_at);
create index if not exists analytics_complaints_scope_idx on public.complaints(village_id,neighborhood_id,created_at);
create index if not exists analytics_residents_scope_idx on public.residents(village_id,neighborhood_id,status);
create index if not exists analytics_households_scope_idx on public.households(village_id,neighborhood_id,active);

create function public.get_dashboard_summary(p_village_id uuid,p_neighborhood_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  report_access boolean;
  service_access boolean;
  complaint_access boolean;
  population_access boolean;
  budget_access boolean;
  project_access boolean;
  business_access boolean;
  scope_neighborhoods uuid[];
  scope_name text;
  neighborhood_name text;
  month_start date;
  services_data jsonb;
  complaints_data jsonb;
  population_data jsonb;
  budget_data jsonb;
  projects_data jsonb;
  businesses_data jsonb;
  satisfaction_data jsonb;
  monthly_data jsonb;
begin
  if not public.is_active_user() or coalesce(auth.jwt()->>'aal','aal1')<>'aal2' then
    raise exception 'Verified administrative session required' using errcode='42501';
  end if;
  select name into scope_name from public.villages where id=p_village_id and active and is_demo;
  if scope_name is null then raise exception 'Invalid demonstration territory' using errcode='42501'; end if;
  if p_neighborhood_id is not null then
    select name into neighborhood_name from public.neighborhoods where id=p_neighborhood_id and village_id=p_village_id and active;
    if neighborhood_name is null then raise exception 'Invalid neighborhood scope' using errcode='42501'; end if;
    select array_agg(id) into scope_neighborhoods from public.neighborhoods where village_id=p_village_id and active and (id=p_neighborhood_id or parent_id=p_neighborhood_id);
  end if;
  report_access:=public.has_permission('reports.read',p_village_id,p_neighborhood_id);
  service_access:=report_access or public.has_permission('services.read',p_village_id,p_neighborhood_id);
  complaint_access:=report_access or public.has_permission('complaints.read',p_village_id,p_neighborhood_id);
  population_access:=report_access or public.has_permission('population.read',p_village_id,p_neighborhood_id);
  budget_access:=p_neighborhood_id is null and (report_access or public.has_permission('budgets.manage',p_village_id,null));
  project_access:=report_access or public.has_permission('projects.manage',p_village_id,p_neighborhood_id);
  business_access:=report_access or public.has_permission('businesses.manage',p_village_id,p_neighborhood_id);
  if not (report_access or service_access or complaint_access or population_access or budget_access or project_access or business_access) then
    raise exception 'Dashboard territory access denied' using errcode='42501';
  end if;
  month_start:=date_trunc('month',now() at time zone 'Asia/Jakarta')::date;

  if service_access then
    with scoped as (
      select r.* from public.service_requests r where r.village_id=p_village_id and r.is_demo and (p_neighborhood_id is null or r.neighborhood_id=any(scope_neighborhoods))
    ) select jsonb_build_object(
      'total',count(*),
      'submitted',count(*) filter(where status='submitted'),
      'in_review',count(*) filter(where status='in_review'),
      'needs_revision',count(*) filter(where status='needs_revision'),
      'verified',count(*) filter(where status='verified'),
      'approved',count(*) filter(where status='approved'),
      'completed',count(*) filter(where status='completed'),
      'rejected',count(*) filter(where status='rejected'),
      'cancelled',count(*) filter(where status='cancelled'),
      'active',count(*) filter(where status not in ('completed','rejected','cancelled')),
      'overdue',count(*) filter(where status not in ('completed','rejected','cancelled') and due_at<now()),
      'sla_eligible',count(*) filter(where status='completed' and completed_at is not null and due_at is not null),
      'sla_met',count(*) filter(where status='completed' and completed_at is not null and due_at is not null and completed_at<=due_at),
      'sla_percent',round(100.0*(count(*) filter(where status='completed' and completed_at is not null and due_at is not null and completed_at<=due_at))/nullif(count(*) filter(where status='completed' and completed_at is not null and due_at is not null),0),2),
      'average_completion_hours',round(avg(extract(epoch from (completed_at-submitted_at))/3600) filter(where status='completed' and completed_at>=submitted_at),2)
    ) into services_data from scoped;
  end if;

  if complaint_access then
    select jsonb_build_object(
      'total',count(*),
      'submitted',count(*) filter(where status='submitted'),
      'verified',count(*) filter(where status='verified'),
      'in_progress',count(*) filter(where status='in_progress'),
      'needs_information',count(*) filter(where status='needs_information'),
      'resolved',count(*) filter(where status='resolved'),
      'closed',count(*) filter(where status='closed'),
      'rejected',count(*) filter(where status='rejected'),
      'referred',count(*) filter(where status='referred'),
      'active',count(*) filter(where status in ('submitted','verified','in_progress','needs_information','referred')),
      'urgent',count(*) filter(where priority='urgent' and status not in ('resolved','closed','rejected')),
      'resolution_percent',round(100.0*(count(*) filter(where status in ('resolved','closed')))/nullif(count(*),0),2),
      'average_resolution_hours',round(avg(extract(epoch from (resolved_at-created_at))/3600) filter(where resolved_at>=created_at),2)
    ) into complaints_data from public.complaints where village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods));
  end if;

  if population_access then
    select jsonb_build_object(
      'residents',count(*) filter(where status='active'),
      'male',count(*) filter(where status='active' and gender='male'),
      'female',count(*) filter(where status='active' and gender='female'),
      'unspecified',count(*) filter(where status='active' and gender='unspecified'),
      'households',(select count(*) from public.households h where h.village_id=p_village_id and h.is_demo and h.active and (p_neighborhood_id is null or h.neighborhood_id=any(scope_neighborhoods))),
      'rt',(select count(*) from public.neighborhoods n where n.village_id=p_village_id and n.active and n.kind='rt' and (p_neighborhood_id is null or n.id=any(scope_neighborhoods))),
      'rw',(select count(*) from public.neighborhoods n where n.village_id=p_village_id and n.active and n.kind='rw' and (p_neighborhood_id is null or n.id=any(scope_neighborhoods)))
    ) into population_data from public.residents where village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods));
  end if;

  if budget_access then
    with allocation as (
      select coalesce(sum(allocated_amount),0) amount,count(*) programs from public.budgets where village_id=p_village_id and is_demo and fiscal_year=extract(year from month_start) and (published or public.has_permission('budgets.manage',p_village_id,null))
    ), realization as (
      select coalesce(sum(r.amount),0) amount from public.budget_realizations r join public.budgets b on b.id=r.budget_id and b.village_id=r.village_id where r.village_id=p_village_id and r.is_demo and b.is_demo and b.fiscal_year=extract(year from month_start) and r.transaction_date<=(now() at time zone 'Asia/Jakarta')::date and ((r.published and b.published) or public.has_permission('budgets.manage',p_village_id,null))
    ) select jsonb_build_object('year',extract(year from month_start),'allocated',a.amount,'realized',r.amount,'programs',a.programs,'realization_percent',round(100.0*r.amount/nullif(a.amount,0),2)) into budget_data from allocation a cross join realization r;
  end if;

  if project_access then
    select jsonb_build_object('total',count(*),'planned',count(*) filter(where status='planned'),'in_progress',count(*) filter(where status='in_progress'),'completed',count(*) filter(where status='completed'),'delayed',count(*) filter(where status='delayed'),'cancelled',count(*) filter(where status='cancelled'),'average_progress',round(avg(progress),2)) into projects_data
    from public.development_projects where village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods)) and (published or public.has_permission('projects.manage',p_village_id,neighborhood_id));
  end if;

  if business_access then
    select jsonb_build_object('total',count(*),'approved',count(*) filter(where moderation_status='approved'),'published',count(*) filter(where published and consent_confirmed),'in_review',count(*) filter(where moderation_status='in_review')) into businesses_data
    from public.businesses where village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods)) and ((published and consent_confirmed) or public.has_permission('businesses.manage',p_village_id,neighborhood_id));
  end if;

  if report_access then
    select jsonb_build_object('responses',count(*),'average_rating',round(avg(s.rating),2)) into satisfaction_data from public.satisfaction_surveys s join public.service_requests r on r.id=s.request_id and r.village_id=s.village_id where s.village_id=p_village_id and s.is_demo and r.is_demo and (p_neighborhood_id is null or r.neighborhood_id=any(scope_neighborhoods));
  end if;

  with months as (
    select (month_start-i*interval '1 month')::date as period from generate_series(0,5) i
  ), service_months as (
    select date_trunc('month',submitted_at at time zone 'Asia/Jakarta')::date as period,count(*) as total from public.service_requests where service_access and village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods)) and submitted_at>=((month_start-interval '5 months') at time zone 'Asia/Jakarta') and submitted_at<=now() group by 1
  ), complaint_months as (
    select date_trunc('month',created_at at time zone 'Asia/Jakarta')::date as period,count(*) as total from public.complaints where complaint_access and village_id=p_village_id and is_demo and (p_neighborhood_id is null or neighborhood_id=any(scope_neighborhoods)) and created_at>=((month_start-interval '5 months') at time zone 'Asia/Jakarta') and created_at<=now() group by 1
  ) select coalesce(jsonb_agg(jsonb_build_object('month',to_char(m.period,'YYYY-MM'),'services',case when service_access then coalesce(s.total,0) else null end,'complaints',case when complaint_access then coalesce(c.total,0) else null end) order by m.period),'[]'::jsonb) into monthly_data from months m left join service_months s using(period) left join complaint_months c using(period);

  return jsonb_build_object('village_id',p_village_id,'village_name',scope_name,'neighborhood_id',p_neighborhood_id,'neighborhood_name',neighborhood_name,'generated_at',now(),'timezone','Asia/Jakarta','is_demo',true,'services',services_data,'complaints',complaints_data,'population',population_data,'budget',budget_data,'projects',projects_data,'businesses',businesses_data,'satisfaction',satisfaction_data,'monthly',monthly_data,'can_export',public.has_permission('reports.export',p_village_id,p_neighborhood_id));
end;
$$;

revoke all on function public.get_dashboard_summary(uuid,uuid) from public,anon,authenticated;
grant execute on function public.get_dashboard_summary(uuid,uuid) to authenticated;

commit;
