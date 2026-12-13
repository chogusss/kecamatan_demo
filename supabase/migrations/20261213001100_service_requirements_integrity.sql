begin;

create function public.validate_service_requirement_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  service_record public.service_types;
begin
  if tg_op='UPDATE' and old.service_type_id is distinct from new.service_type_id then
    raise exception 'Changing the parent service is not permitted' using errcode='22023';
  end if;

  select * into service_record from public.service_types where id=new.service_type_id for update;
  if not found or not service_record.is_demo then
    raise exception 'Demonstration service unavailable' using errcode='22023';
  end if;

  if service_record.active then
    raise exception 'Deactivate the service before modifying requirements' using errcode='22023';
  end if;

  if exists(select 1 from public.service_requests r where r.service_type_id=service_record.id and r.status not in ('completed','rejected','cancelled')) then
    raise exception 'Pending requests must be resolved before modifying requirements' using errcode='22023';
  end if;

  if char_length(trim(new.name))=0 then
    raise exception 'Requirement name cannot be empty' using errcode='22023';
  end if;

  new.name:=trim(new.name);
  new.description:=trim(new.description);
  return new;
end;
$$;

create trigger service_requirements_validate_change
before insert or update on public.service_requirements
for each row execute function public.validate_service_requirement_change();

revoke all on function public.validate_service_requirement_change() from public,anon,authenticated;

commit;
