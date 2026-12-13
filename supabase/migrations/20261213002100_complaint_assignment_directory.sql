begin;

create function public.list_complaint_assignees(p_complaint_id uuid)
returns table(id uuid,full_name text)
language plpgsql stable security definer set search_path='' as $$
declare c public.complaints;
begin
  select * into c from public.complaints where complaints.id=p_complaint_id and is_demo;
  if not found or not public.is_active_user() then raise exception 'Complaint unavailable' using errcode='42501'; end if;
  if not public.has_permission('complaints.manage',c.village_id,c.neighborhood_id) then raise exception 'Access denied' using errcode='42501'; end if;
  if not exists(select 1 from public.villages v where v.id=c.village_id and v.active and v.is_demo) then raise exception 'Demo workflow unavailable' using errcode='42501'; end if;
  return query
    select distinct p.id,p.full_name
    from public.profiles p
    join public.user_roles ur on ur.user_id=p.id
    join public.role_permissions rp on rp.role_code=ur.role_code
    where p.active and ur.village_id=c.village_id and ur.neighborhood_id is null
      and rp.permission_code='complaints.manage'
    order by p.full_name,p.id;
end;
$$;

revoke all on function public.list_complaint_assignees(uuid) from public,anon,authenticated;
grant execute on function public.list_complaint_assignees(uuid) to authenticated;

commit;
