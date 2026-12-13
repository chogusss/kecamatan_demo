begin;

alter table public.queues
  add column called_at timestamptz,
  add column served_at timestamptz,
  add column cancelled_at timestamptz,
  add column updated_at timestamptz not null default now();

create index queues_daily_status_idx on public.queues(village_id,queue_date,status,queue_number);
create trigger queues_touch before update on public.queues for each row execute function public.set_updated_at();

create table public.queue_history (
  id uuid primary key default gen_random_uuid(),
  queue_id uuid not null references public.queues(id),
  actor_id uuid not null references public.profiles(id),
  previous_status text,
  new_status text not null check(new_status in ('waiting','called','served','cancelled')),
  note text not null default '' check(char_length(note)<=1000),
  created_at timestamptz not null default now()
);

create index queue_history_queue_idx on public.queue_history(queue_id,created_at);
alter table public.queue_history enable row level security;
revoke all on public.queue_history from public,anon,authenticated;
grant select on public.queue_history to authenticated;
create policy queue_history_read on public.queue_history for select to authenticated using(exists(select 1 from public.queues q where q.id=queue_id));

create function public.create_service_queue(p_request_id uuid,p_queue_date date default null)
returns public.queues
language plpgsql security definer set search_path='' as $$
declare
  r public.service_requests;
  q public.queues;
  today_date date:=(now() at time zone 'Asia/Jakarta')::date;
  target_date date;
  next_number integer;
begin
  select * into r from public.service_requests where id=p_request_id and is_demo for update;
  if not found or not public.has_permission('services.verify',r.village_id,r.neighborhood_id) then
    raise exception 'Queue creation denied' using errcode='42501';
  end if;
  if not exists(select 1 from public.villages where id=r.village_id and active and is_demo) then
    raise exception 'Demonstration territory unavailable' using errcode='42501';
  end if;
  if r.status not in ('submitted','in_review','verified','approved') then
    raise exception 'Request is not eligible for queue registration' using errcode='22023';
  end if;
  target_date:=coalesce(p_queue_date,today_date);
  if target_date<today_date or target_date>today_date+30 then
    raise exception 'Queue date must be within the next 30 days' using errcode='22023';
  end if;
  select * into q from public.queues where request_id=r.id;
  if found then
    raise exception 'This request already has a queue number' using errcode='23505';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(r.village_id::text||':'||target_date::text,0));
  select coalesce(max(queue_number),0)+1 into next_number from public.queues where village_id=r.village_id and queue_date=target_date;
  insert into public.queues(village_id,request_id,queue_date,queue_number)
  values(r.village_id,r.id,target_date,next_number) returning * into q;
  insert into public.queue_history(queue_id,actor_id,new_status,note)
  values(q.id,auth.uid(),'waiting','Antrean demonstrasi didaftarkan');
  return q;
end;
$$;

create function public.transition_service_queue(p_queue_id uuid,p_next_status text,p_note text default '')
returns public.queues
language plpgsql security definer set search_path='' as $$
declare
  q public.queues;
  r public.service_requests;
  old_status text;
  note_text text:=trim(coalesce(p_note,''));
  today_date date:=(now() at time zone 'Asia/Jakarta')::date;
begin
  select * into q from public.queues where id=p_queue_id;
  if not found then raise exception 'Queue unavailable' using errcode='42501'; end if;
  select * into r from public.service_requests where id=q.request_id and village_id=q.village_id and is_demo for update;
  if not found or not public.has_permission('services.verify',r.village_id,r.neighborhood_id) then
    raise exception 'Queue transition denied' using errcode='42501';
  end if;
  if not exists(select 1 from public.villages where id=r.village_id and active and is_demo) then
    raise exception 'Demonstration territory unavailable' using errcode='42501';
  end if;
  select * into q from public.queues where id=p_queue_id for update;
  old_status:=q.status;
  if not ((old_status='waiting' and p_next_status in ('called','cancelled')) or (old_status='called' and p_next_status in ('served','cancelled'))) then
    raise exception 'Invalid queue transition' using errcode='22023';
  end if;
  if p_next_status in ('called','served') and q.queue_date<>today_date then
    raise exception 'Only queues scheduled for today may be called or served' using errcode='22023';
  end if;
  if p_next_status='called' and r.status not in ('submitted','in_review','verified','approved') then
    raise exception 'The associated request is no longer eligible' using errcode='22023';
  end if;
  if char_length(note_text)>1000 or (p_next_status='cancelled' and note_text='') then
    raise exception 'A valid cancellation note is required' using errcode='22023';
  end if;
  update public.queues set status=p_next_status,
    called_at=case when p_next_status='called' then now() else called_at end,
    served_at=case when p_next_status='served' then now() else served_at end,
    cancelled_at=case when p_next_status='cancelled' then now() else cancelled_at end
  where id=q.id returning * into q;
  insert into public.queue_history(queue_id,actor_id,previous_status,new_status,note)
  values(q.id,auth.uid(),old_status,p_next_status,note_text);
  return q;
end;
$$;

create function public.cancel_queue_for_terminal_request() returns trigger
language plpgsql security definer set search_path='' as $$
declare affected public.queues;
begin
  if new.status in ('cancelled','rejected','completed') and old.status is distinct from new.status then
    for affected in select * from public.queues where request_id=new.id and status in ('waiting','called') for update loop
      update public.queues set status='cancelled',cancelled_at=now() where id=affected.id;
      insert into public.queue_history(queue_id,actor_id,previous_status,new_status,note)
      values(affected.id,coalesce(auth.uid(),new.applicant_id),affected.status,'cancelled','Permohonan terkait telah mencapai status terminal');
    end loop;
  end if;
  return new;
end;
$$;

create trigger service_requests_cancel_queue after update of status on public.service_requests for each row execute function public.cancel_queue_for_terminal_request();

revoke all on function public.create_service_queue(uuid,date),public.transition_service_queue(uuid,text,text),public.cancel_queue_for_terminal_request() from public,anon,authenticated;
grant execute on function public.create_service_queue(uuid,date),public.transition_service_queue(uuid,text,text) to authenticated;

commit;
