begin;

create function public.notify_queue_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  q public.queues;
  r public.service_requests;
  notification_title text;
  notification_message text;
  number_label text;
begin
  select * into q from public.queues where id=new.queue_id;
  if not found then return new; end if;
  select * into r from public.service_requests where id=q.request_id and village_id=q.village_id and is_demo;
  if not found then return new; end if;
  number_label:=lpad(q.queue_number::text,greatest(3,char_length(q.queue_number::text)),'0');
  case new.new_status
    when 'waiting' then
      notification_title:='Nomor antrean diterbitkan';
      notification_message:='Nomor antrean simulasi '||number_label||' dijadwalkan pada '||to_char(q.queue_date,'DD-MM-YYYY')||'.';
    when 'called' then
      notification_title:='Nomor antrean dipanggil';
      notification_message:='Antrean simulasi '||number_label||' telah dipanggil oleh petugas.';
    when 'served' then
      notification_title:='Antrean telah dilayani';
      notification_message:='Pelayanan antrean simulasi '||number_label||' telah selesai. Periksa status permohonan secara terpisah.';
    when 'cancelled' then
      notification_title:='Antrean dibatalkan';
      notification_message:='Antrean simulasi '||number_label||' dibatalkan. Buka detail permohonan untuk melihat riwayat.';
    else return new;
  end case;
  insert into public.notifications(user_id,village_id,event_key,category,title,message,action_path)
  values(r.applicant_id,r.village_id,'queue:'||new.id::text,'service',notification_title,notification_message,'/app/layanan/'||r.id::text)
  on conflict(event_key) do nothing;
  return new;
end;
$$;

create trigger notify_queue_history after insert on public.queue_history
for each row execute function public.notify_queue_event();

revoke all on function public.notify_queue_event() from public,anon,authenticated;

commit;
