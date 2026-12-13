begin;

create function public.list_managed_users(p_village_id uuid default null,p_search text default '',p_limit integer default 50,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb; total_count bigint; global_access boolean;
begin
  global_access:=public.has_permission('users.manage',null,null);
  if not global_access and (p_village_id is null or not public.has_permission('users.read',p_village_id,null)) then
    raise exception 'User management access denied' using errcode='42501';
  end if;
  if p_village_id is not null and not exists(select 1 from public.villages where id=p_village_id and active and is_demo) then
    raise exception 'Demonstration territory unavailable' using errcode='42501';
  end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset<0 or char_length(coalesce(p_search,''))>120 then
    raise exception 'Invalid pagination or search parameters' using errcode='22023';
  end if;
  select count(*) into total_count from public.profiles p
  where (p_village_id is null or exists(select 1 from public.user_roles ur where ur.user_id=p.id and ur.village_id=p_village_id))
  and strpos(lower(p.full_name),lower(trim(coalesce(p_search,''))))>0;
  select coalesce(jsonb_agg(to_jsonb(u) order by u.created_at desc,u.id),'[]'::jsonb) into result from (
    select p.id,p.full_name,p.active,p.verified_at,p.created_at,
      coalesce((select jsonb_agg(jsonb_build_object('id',ur.id,'role_code',ur.role_code,'village_id',ur.village_id,'neighborhood_id',ur.neighborhood_id,'assigned_at',ur.created_at) order by ur.role_code,ur.id)
      from public.user_roles ur where ur.user_id=p.id and (global_access or ur.village_id=p_village_id)),'[]'::jsonb) as assignments
    from public.profiles p
    where (p_village_id is null or exists(select 1 from public.user_roles ur where ur.user_id=p.id and ur.village_id=p_village_id))
    and strpos(lower(p.full_name),lower(trim(coalesce(p_search,''))))>0
    order by p.created_at desc,p.id limit p_limit offset p_offset
  ) u;
  return jsonb_build_object('items',result,'total',total_count,'can_manage',global_access);
end;
$$;

create function public.set_managed_user_active(p_user_id uuid,p_active boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target public.profiles;
begin
  if not public.has_permission('users.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('pamulang:access-management',0));
  if not public.has_permission('users.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if p_user_id=auth.uid() or p_active is null then raise exception 'Self modification is prohibited' using errcode='22023'; end if;
  if exists(select 1 from public.user_roles where user_id=p_user_id and role_code='super_admin') then
    raise exception 'Super administrator accounts require trusted operator intervention' using errcode='42501';
  end if;
  update public.profiles set active=p_active where id=p_user_id returning * into target;
  if not found then raise exception 'Account unavailable' using errcode='22023'; end if;
  return jsonb_build_object('id',target.id,'active',target.active);
end;
$$;

create function public.assign_managed_user_role(p_user_id uuid,p_role_code text,p_village_id uuid,p_neighborhood_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare assignment public.user_roles; role_scope text;
begin
  if not public.has_permission('roles.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('pamulang:access-management',0));
  if not public.has_permission('roles.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  if p_user_id=auth.uid() or p_role_code is null or p_role_code not in ('rt_head','rw_head','service_officer','village_operator','village_admin','village_secretary','village_head') then
    raise exception 'Role assignment prohibited' using errcode='42501';
  end if;
  if not exists(select 1 from public.profiles where id=p_user_id and active) then raise exception 'Active account required' using errcode='22023'; end if;
  if exists(select 1 from public.user_roles where user_id=p_user_id and role_code='super_admin') then raise exception 'Protected account' using errcode='42501'; end if;
  if not exists(select 1 from public.villages where id=p_village_id and active and is_demo) then raise exception 'Demo territory unavailable' using errcode='22023'; end if;
  select scope_type into role_scope from public.roles where code=p_role_code;
  if role_scope='neighborhood' then
    if not exists(select 1 from public.neighborhoods where id=p_neighborhood_id and village_id=p_village_id and active and kind=case when p_role_code='rt_head' then 'rt' else 'rw' end) then
      raise exception 'Invalid neighborhood assignment' using errcode='22023';
    end if;
  elsif role_scope='village' and p_neighborhood_id is not null then
    raise exception 'Village role cannot have neighborhood scope' using errcode='22023';
  end if;
  insert into public.user_roles(user_id,role_code,village_id,neighborhood_id,assigned_by)
  values(p_user_id,p_role_code,p_village_id,p_neighborhood_id,auth.uid()) returning * into assignment;
  return to_jsonb(assignment);
end;
$$;

create function public.revoke_managed_user_role(p_assignment_id uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare assignment public.user_roles;
begin
  if not public.has_permission('roles.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('pamulang:access-management',0));
  if not public.has_permission('roles.manage',null,null) then raise exception 'Access denied' using errcode='42501'; end if;
  select * into assignment from public.user_roles where id=p_assignment_id for update;
  if not found then raise exception 'Assignment unavailable' using errcode='22023'; end if;
  if assignment.user_id=auth.uid() or assignment.role_code in ('citizen','super_admin') or exists(select 1 from public.user_roles where user_id=assignment.user_id and role_code='super_admin') then
    raise exception 'Protected assignment' using errcode='42501';
  end if;
  delete from public.user_roles where id=assignment.id;
  return true;
end;
$$;

revoke all on function public.list_managed_users(uuid,text,integer,integer),public.set_managed_user_active(uuid,boolean),public.assign_managed_user_role(uuid,text,uuid,uuid),public.revoke_managed_user_role(uuid) from public,anon,authenticated;
grant execute on function public.list_managed_users(uuid,text,integer,integer),public.set_managed_user_active(uuid,boolean),public.assign_managed_user_role(uuid,text,uuid,uuid),public.revoke_managed_user_role(uuid) to authenticated;

commit;
