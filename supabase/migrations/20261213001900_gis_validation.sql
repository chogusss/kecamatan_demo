begin;

create function public.validate_geojson_coordinates(p_value jsonb,p_depth integer default 0) returns boolean
language plpgsql immutable set search_path='' as $$
declare item jsonb;
begin
  if p_depth>6 or jsonb_typeof(p_value) is distinct from 'array' or jsonb_array_length(p_value)=0 then return false; end if;
  if jsonb_typeof(p_value->0)='number' then
    if jsonb_array_length(p_value)<>2 or jsonb_typeof(p_value->1) is distinct from 'number' then return false; end if;
    return (p_value->>0)::numeric between -180 and 180 and (p_value->>1)::numeric between -90 and 90;
  end if;
  for item in select value from jsonb_array_elements(p_value) loop
    if not public.validate_geojson_coordinates(item,p_depth+1) then return false; end if;
  end loop;
  return true;
end;
$$;

create function public.validate_map_layer() returns trigger
language plpgsql set search_path='' as $$
declare feature jsonb; geometry jsonb; properties jsonb; geometry_type text;
begin
  if jsonb_typeof(new.geojson) is distinct from 'object' or new.geojson->>'type' is distinct from 'FeatureCollection' or jsonb_typeof(new.geojson->'features') is distinct from 'array' then raise exception 'Invalid GeoJSON FeatureCollection' using errcode='22023'; end if;
  if jsonb_array_length(new.geojson->'features')>1000 or octet_length(new.geojson::text)>2000000 then raise exception 'GeoJSON exceeds layer limits' using errcode='22023'; end if;
  if exists(select 1 from jsonb_object_keys(new.geojson) as k where k not in ('type','features')) then raise exception 'Unsupported GeoJSON collection field' using errcode='22023'; end if;
  for feature in select value from jsonb_array_elements(new.geojson->'features') loop
    if jsonb_typeof(feature) is distinct from 'object' or feature->>'type' is distinct from 'Feature' then raise exception 'Invalid GeoJSON feature' using errcode='22023'; end if;
    if exists(select 1 from jsonb_object_keys(feature) as k where k not in ('type','geometry','properties')) then raise exception 'Unsupported GeoJSON feature field' using errcode='22023'; end if;
    geometry:=feature->'geometry'; properties:=feature->'properties'; geometry_type:=geometry->>'type';
    if jsonb_typeof(geometry) is distinct from 'object' or geometry_type is null or geometry_type not in ('Point','MultiPoint','LineString','MultiLineString','Polygon','MultiPolygon') then raise exception 'Unsupported geometry type' using errcode='22023'; end if;
    if exists(select 1 from jsonb_object_keys(geometry) as k where k not in ('type','coordinates')) then raise exception 'Unsupported geometry field' using errcode='22023'; end if;
    if not public.validate_geojson_coordinates(geometry->'coordinates') then raise exception 'Invalid geographic coordinates' using errcode='22023'; end if;
    if jsonb_typeof(properties) is distinct from 'object' then raise exception 'Feature properties must be an object' using errcode='22023'; end if;
    if exists(select 1 from jsonb_each(properties) p where p.key not in ('name','label','description','category','value','unit','source','status') or jsonb_typeof(p.value) not in ('string','number','boolean','null') or char_length(p.value::text)>500) then raise exception 'Unsupported feature properties' using errcode='22023'; end if;
    if new.category in ('population','complaints_aggregate') and geometry_type not in ('Polygon','MultiPolygon') then raise exception 'Sensitive thematic layers require aggregated area geometry' using errcode='22023'; end if;
  end loop;
  return new;
end;
$$;

create trigger map_layers_validate before insert or update on public.map_layers for each row execute function public.validate_map_layer();
revoke all on function public.validate_map_layer() from public,anon,authenticated;
revoke all on function public.validate_geojson_coordinates(jsonb,integer) from public,anon,authenticated;
grant execute on function public.validate_geojson_coordinates(jsonb,integer) to authenticated;

commit;
