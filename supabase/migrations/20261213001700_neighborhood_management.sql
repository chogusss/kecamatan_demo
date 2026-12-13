begin;

create policy neighborhoods_read_managed on public.neighborhoods for select to authenticated using(public.has_permission('neighborhoods.manage',village_id,null) and exists(select 1 from public.villages v where v.id=village_id and v.active and v.is_demo));

create function public.save_neighborhood(p_id uuid,p_village_id uuid,p_kind text,p_code text,p_name text,p_parent_id uuid default null,p_active boolean default true) returns public.neighborhoods
language plpgsql security definer set search_path='' as $$
declare n public.neighborhoods; code_text text:=upper(trim(coalesce(p_code,''))); name_text text:=trim(coalesce(p_name,''));
begin
  if not public.has_permission('neighborhoods.manage',p_village_id,null) or not exists(select 1 from public.villages where id=p_village_id and active and is_demo) then raise exception 'Access denied' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('neighborhood:'||p_village_id::text,0));
  if p_kind is null or p_kind not in ('rt','rw') or p_active is null or code_text !~ '^[A-Z0-9][A-Z0-9-]{0,29}$' or char_length(name_text) not between 2 and 120 then raise exception 'Invalid neighborhood details' using errcode='22023'; end if;
  if p_kind='rw' and p_parent_id is not null then raise exception 'RW cannot have a parent' using errcode='22023'; end if;
  if p_kind='rt' and not exists(select 1 from public.neighborhoods where id=p_parent_id and village_id=p_village_id and kind='rw' and (active or not p_active)) then raise exception 'Valid parent RW required' using errcode='22023'; end if;
  if p_id is null then
    insert into public.neighborhoods(village_id,kind,code,name,parent_id,active) values(p_village_id,p_kind,code_text,name_text,p_parent_id,p_active) returning * into n;
  else
    select * into n from public.neighborhoods where id=p_id and village_id=p_village_id for update;
    if not found then raise exception 'Neighborhood unavailable' using errcode='42501'; end if;
    if n.kind is distinct from p_kind or n.parent_id is distinct from p_parent_id then raise exception 'Structural transfers require a controlled migration' using errcode='22023'; end if;
    if not p_active and n.active then
      if exists(select 1 from public.neighborhoods where parent_id=n.id and active) then raise exception 'Active RT must be handled first' using errcode='22023'; end if;
      if exists(select 1 from public.households where neighborhood_id=n.id and active) then raise exception 'Active households prevent deactivation' using errcode='22023'; end if;
      if exists(select 1 from public.residents where neighborhood_id=n.id and status='active') then raise exception 'Active residents prevent deactivation' using errcode='22023'; end if;
      if exists(select 1 from public.user_roles where neighborhood_id=n.id) then raise exception 'Role assignments must be revoked first' using errcode='22023'; end if;
      if exists(select 1 from public.neighborhood_members where neighborhood_id=n.id and active) then raise exception 'Active memberships prevent deactivation' using errcode='22023'; end if;
    end if;
    update public.neighborhoods set code=code_text,name=name_text,active=p_active where id=n.id returning * into n;
  end if;
  return n;
end;
$$;

revoke all on function public.save_neighborhood(uuid,uuid,text,text,text,uuid,boolean) from public,anon,authenticated;
grant execute on function public.save_neighborhood(uuid,uuid,text,text,text,uuid,boolean) to authenticated;

commit;
