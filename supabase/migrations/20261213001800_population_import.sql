begin;

create function public.import_demo_population(p_village_id uuid,p_neighborhood_id uuid,p_rows jsonb,p_preview boolean default true) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  item jsonb;
  row_number integer:=0;
  family_key text;
  person_key text;
  person_name text;
  person_birth date;
  family_address text;
  household_uuid uuid;
  household_map jsonb:='{}'::jsonb;
  address_map jsonb:='{}'::jsonb;
  seen_people jsonb:='{}'::jsonb;
  seen_heads jsonb:='{}'::jsonb;
  household_count integer:=0;
  gender_value text;
  relationship_value text;
  education_value text;
  occupation_value text;
  marital_value text;
begin
  if not public.has_permission('population.manage',p_village_id,p_neighborhood_id) or not exists(select 1 from public.villages v join public.neighborhoods n on n.village_id=v.id where v.id=p_village_id and v.active and v.is_demo and n.id=p_neighborhood_id and n.active and n.kind='rt') then raise exception 'Access denied' using errcode='42501'; end if;
  if p_preview is null or jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) not between 1 and 500 then raise exception 'Import requires 1 to 500 rows' using errcode='22023'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('neighborhood:'||p_village_id::text,0));
  perform 1 from public.neighborhoods where id=p_neighborhood_id and active for update;
  if not found then raise exception 'Neighborhood unavailable' using errcode='22023'; end if;
  for item in select value from jsonb_array_elements(p_rows) loop
    row_number:=row_number+1;
    if jsonb_typeof(item)<>'object' then raise exception 'Row %: invalid object',row_number using errcode='22023'; end if;
    if exists(select 1 from jsonb_object_keys(item) k where k not in ('family_key','address_label','full_name','birth_date','gender','family_relationship','education','occupation','marital_status')) then raise exception 'Row %: unsupported field',row_number using errcode='22023'; end if;
    family_key:=upper(trim(coalesce(item->>'family_key','')));
    family_address:=trim(coalesce(item->>'address_label',''));
    person_name:=trim(coalesce(item->>'full_name',''));
    gender_value:=coalesce(item->>'gender','unspecified');
    relationship_value:=coalesce(item->>'family_relationship','other');
    education_value:=coalesce(nullif(trim(item->>'education'),''),'Belum ditentukan');
    occupation_value:=coalesce(nullif(trim(item->>'occupation'),''),'Belum ditentukan');
    marital_value:=coalesce(nullif(trim(item->>'marital_status'),''),'unspecified');
    if family_key !~ '^DEMO-[A-Z0-9-]{1,40}$' or char_length(family_address) not between 3 and 300 or char_length(person_name) not between 2 and 120 then raise exception 'Row %: invalid synthetic identity',row_number using errcode='22023'; end if;
    if coalesce(item->>'birth_date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Row %: invalid date format',row_number using errcode='22023'; end if;
    begin person_birth:=(item->>'birth_date')::date; exception when others then raise exception 'Row %: invalid birth date',row_number using errcode='22023'; end;
    if person_birth<date '1900-01-01' or person_birth>(now() at time zone 'Asia/Jakarta')::date then raise exception 'Row %: invalid birth date',row_number using errcode='22023'; end if;
    if gender_value not in ('male','female','unspecified') or relationship_value not in ('head','spouse','child','parent','other') or marital_value not in ('single','married','divorced','widowed','unspecified') or char_length(education_value)>120 or char_length(occupation_value)>120 then raise exception 'Row %: invalid demographic fields',row_number using errcode='22023'; end if;
    person_key:=jsonb_build_array(lower(person_name),person_birth,gender_value)::text;
    if seen_people ? person_key or exists(select 1 from public.residents r where r.village_id=p_village_id and lower(trim(r.full_name))=lower(person_name) and r.birth_date=person_birth and r.gender=gender_value) then raise exception 'Row %: potential duplicate resident',row_number using errcode='22023'; end if;
    seen_people:=seen_people||jsonb_build_object(person_key,true);
    if relationship_value='head' then
      if seen_heads ? family_key then raise exception 'Row %: duplicate family head',row_number using errcode='22023'; end if;
      seen_heads:=seen_heads||jsonb_build_object(family_key,true);
    end if;
    if address_map ? family_key and address_map->>family_key<>family_address then raise exception 'Row %: inconsistent family address',row_number using errcode='22023'; end if;
    if not (address_map ? family_key) then
      address_map:=address_map||jsonb_build_object(family_key,family_address);
      household_count:=household_count+1;
      if not p_preview then
        insert into public.households(village_id,neighborhood_id,address_label) values(p_village_id,p_neighborhood_id,family_address) returning id into household_uuid;
        household_map:=household_map||jsonb_build_object(family_key,household_uuid);
      end if;
    end if;
    if not p_preview then
      household_uuid:=(household_map->>family_key)::uuid;
      insert into public.residents(village_id,neighborhood_id,household_id,full_name,birth_date,gender,family_relationship,education,occupation,marital_status) values(p_village_id,p_neighborhood_id,household_uuid,person_name,person_birth,gender_value,relationship_value,education_value,occupation_value,marital_value);
    end if;
  end loop;
  if exists(select 1 from jsonb_object_keys(address_map) k where not (seen_heads ? k)) then raise exception 'Each household requires exactly one family head' using errcode='22023'; end if;
  return jsonb_build_object('preview',p_preview,'residents',row_number,'households',household_count,'is_demo',true);
end;
$$;

revoke all on function public.import_demo_population(uuid,uuid,jsonb,boolean) from public,anon,authenticated;
grant execute on function public.import_demo_population(uuid,uuid,jsonb,boolean) to authenticated;

commit;
