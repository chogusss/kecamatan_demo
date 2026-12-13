begin;

create index ai_knowledge_search_idx on public.ai_knowledge_base using gin(to_tsvector('simple',title||' '||category||' '||content)) where status='approved' and is_demo;

create function public.search_public_knowledge(p_query text,p_village_id uuid default null,p_limit integer default 5)
returns table(id uuid,village_id uuid,title text,category text,excerpt text,source_url text,source_date date,reviewed_at timestamptz,relevance real)
language plpgsql stable security definer set search_path='' as $$
declare q text:=trim(coalesce(p_query,'')); search_query tsquery;
begin
  if char_length(q) not between 3 and 300 or p_limit is null or p_limit not between 1 and 10 then raise exception 'Invalid search parameters' using errcode='22023'; end if;
  if p_village_id is not null and not exists(select 1 from public.villages v where v.id=p_village_id and v.active and v.is_demo) then raise exception 'Demo village unavailable' using errcode='22023'; end if;
  search_query:=pg_catalog.plainto_tsquery('simple',q);
  if pg_catalog.numnode(search_query)=0 then return; end if;
  return query
  select k.id,k.village_id,k.title,k.category,
    left(pg_catalog.ts_headline('simple',k.content,search_query,'StartSel=, StopSel=, MaxWords=100, MinWords=20, MaxFragments=2'),1500),
    k.source_url,k.source_date,k.reviewed_at,
    pg_catalog.ts_rank(pg_catalog.to_tsvector('simple',k.title||' '||k.category||' '||k.content),search_query)
  from public.ai_knowledge_base k
  where k.status='approved' and k.is_demo and k.reviewed_at is not null
    and (k.village_id is null or exists(select 1 from public.villages v where v.id=k.village_id and v.active and v.is_demo))
    and (p_village_id is null or k.village_id is null or k.village_id=p_village_id)
    and pg_catalog.to_tsvector('simple',k.title||' '||k.category||' '||k.content) @@ search_query
  order by 9 desc,k.reviewed_at desc,k.id
  limit p_limit;
end;
$$;

revoke all on function public.search_public_knowledge(text,uuid,integer) from public,anon,authenticated;
grant execute on function public.search_public_knowledge(text,uuid,integer) to anon,authenticated;

commit;
