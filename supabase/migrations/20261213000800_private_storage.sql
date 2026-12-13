begin;

-- Private storage for synthetic demonstration attachments only.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('pamulang-demo-attachments','pamulang-demo-attachments',false,5242880,array['application/pdf','image/jpeg','image/png'])
on conflict(id) do update set public=false,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;

alter table public.service_documents add column scan_status text not null default 'pending' check(scan_status in ('pending','clean','rejected'));
alter table public.service_documents add column scanned_at timestamptz;
alter table public.complaint_attachments add column scan_status text not null default 'pending' check(scan_status in ('pending','clean','rejected'));
alter table public.complaint_attachments add column scanned_at timestamptz;

create index service_documents_request_idx on public.service_documents(request_id,scan_status);
create index complaint_attachments_complaint_idx on public.complaint_attachments(complaint_id,scan_status);

grant select on public.service_documents,public.complaint_attachments to authenticated;

create policy service_documents_read on public.service_documents for select to authenticated using(public.is_active_user() and exists(select 1 from public.service_requests r where r.id=request_id and r.is_demo and (r.applicant_id=auth.uid() or (scan_status='clean' and public.has_permission('services.read',r.village_id,r.neighborhood_id)))));
create policy complaint_attachments_read on public.complaint_attachments for select to authenticated using(public.is_active_user() and exists(select 1 from public.complaints c where c.id=complaint_id and c.is_demo and (c.reporter_id=auth.uid() or (scan_status='clean' and public.has_permission('complaints.read',c.village_id,c.neighborhood_id)))));

-- Object path: user UUID / service or complaint / request UUID / file UUID.extension.
create function public.can_upload_demo_attachment(p_path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare parts text[]; record_id uuid;
begin
  if auth.uid() is null or not public.is_active_user() then return false; end if;
  if p_path is null or p_path !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(service|complaint)/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](pdf|jpg|jpeg|png)$' then return false; end if;
  parts:=string_to_array(p_path,'/');
  if parts[1]<>auth.uid()::text then return false; end if;
  record_id:=parts[3]::uuid;
  if parts[2]='service' then
    return public.has_permission('services.submit') and exists(select 1 from public.service_requests r join public.villages v on v.id=r.village_id where r.id=record_id and r.applicant_id=auth.uid() and r.status in ('submitted','needs_revision') and r.is_demo and v.active and v.is_demo);
  elsif parts[2]='complaint' then
    return public.has_permission('complaints.submit') and exists(select 1 from public.complaints c join public.villages v on v.id=c.village_id where c.id=record_id and c.reporter_id=auth.uid() and c.status in ('submitted','needs_information') and c.is_demo and v.active and v.is_demo);
  end if;
  return false;
end;
$$;

create function public.can_read_demo_attachment(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
select public.is_active_user() and (
  exists(select 1 from public.service_documents d join public.service_requests r on r.id=d.request_id join public.villages v on v.id=r.village_id where d.object_path=p_path and d.scan_status='clean' and r.is_demo and v.active and v.is_demo and (r.applicant_id=auth.uid() or public.has_permission('services.read',r.village_id,r.neighborhood_id)))
  or exists(select 1 from public.complaint_attachments a join public.complaints c on c.id=a.complaint_id join public.villages v on v.id=c.village_id where a.object_path=p_path and a.scan_status='clean' and c.is_demo and v.active and v.is_demo and (c.reporter_id=auth.uid() or public.has_permission('complaints.read',c.village_id,c.neighborhood_id)))
);
$$;

create policy pamulang_attachment_upload on storage.objects for insert to authenticated with check(bucket_id='pamulang-demo-attachments' and public.can_upload_demo_attachment(name));
create policy pamulang_attachment_download on storage.objects for select to authenticated using(bucket_id='pamulang-demo-attachments' and public.can_read_demo_attachment(name));

-- Restrictive policies also protect this bucket if unrelated permissive policies exist.
create policy pamulang_attachment_upload_boundary on storage.objects as restrictive for insert to anon,authenticated with check(bucket_id<>'pamulang-demo-attachments' or (auth.uid() is not null and public.can_upload_demo_attachment(name)));
create policy pamulang_attachment_read_boundary on storage.objects as restrictive for select to anon,authenticated using(bucket_id<>'pamulang-demo-attachments' or (auth.uid() is not null and public.can_read_demo_attachment(name)));
create policy pamulang_attachment_no_overwrite on storage.objects as restrictive for update to anon,authenticated using(bucket_id<>'pamulang-demo-attachments') with check(bucket_id<>'pamulang-demo-attachments');
create policy pamulang_attachment_no_delete on storage.objects as restrictive for delete to anon,authenticated using(bucket_id<>'pamulang-demo-attachments');

-- Register an existing upload. Size and MIME metadata are read from Storage.
-- These metadata checks do not replace content inspection or malware scanning.
create function public.register_demo_attachment(p_path text,p_original_name text,p_requirement_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare parts text[]; record_id uuid; object_metadata jsonb; object_size bigint; object_mime text; extension text; document_id uuid; service_id uuid;
begin
  if not public.can_upload_demo_attachment(p_path) then raise exception 'Upload not authorized' using errcode='42501'; end if;
  if p_original_name is null or char_length(trim(p_original_name)) not between 1 and 255 or p_original_name ~ '[[:cntrl:]/]' or strpos(p_original_name,chr(92))>0 then raise exception 'Invalid file name' using errcode='22023'; end if;
  parts:=string_to_array(p_path,'/');
  record_id:=parts[3]::uuid;
  extension:=split_part(parts[4],'.',2);
  if parts[2]='service' then
    select r.service_type_id into service_id from public.service_requests r where r.id=record_id and r.applicant_id=auth.uid() for update;
    if not found then raise exception 'Request unavailable' using errcode='42501'; end if;
    if p_requirement_id is not null and not exists(select 1 from public.service_requirements sr where sr.id=p_requirement_id and sr.service_type_id=service_id) then raise exception 'Invalid service requirement' using errcode='22023'; end if;
    if (select count(*) from public.service_documents where request_id=record_id)>=20 then raise exception 'Attachment limit reached' using errcode='22023'; end if;
  else
    perform 1 from public.complaints c where c.id=record_id and c.reporter_id=auth.uid() for update;
    if not found then raise exception 'Complaint unavailable' using errcode='42501'; end if;
    if p_requirement_id is not null then raise exception 'Unexpected service requirement' using errcode='22023'; end if;
    if (select count(*) from public.complaint_attachments where complaint_id=record_id)>=10 then raise exception 'Attachment limit reached' using errcode='22023'; end if;
  end if;
  if not public.can_upload_demo_attachment(p_path) then raise exception 'Request status no longer permits uploads' using errcode='42501'; end if;
  select o.metadata into object_metadata from storage.objects o where o.bucket_id='pamulang-demo-attachments' and o.name=p_path;
  if not found then raise exception 'Uploaded object unavailable' using errcode='22023'; end if;
  if coalesce(object_metadata->>'size','') !~ '^[0-9]{1,10}$' then raise exception 'Invalid object size' using errcode='22023'; end if;
  object_size:=(object_metadata->>'size')::bigint;
  object_mime:=object_metadata->>'mimetype';
  if object_size not between 1 and 5242880 then raise exception 'File exceeds size limit' using errcode='22023'; end if;
  if object_mime is null or not ((object_mime='application/pdf' and extension='pdf') or (object_mime='image/jpeg' and extension in ('jpg','jpeg')) or (object_mime='image/png' and extension='png')) then raise exception 'Unsupported file type' using errcode='22023'; end if;
  if parts[2]='service' then
    insert into public.service_documents(request_id,requirement_id,object_path,original_name,mime_type,size_bytes,uploaded_by) values(record_id,p_requirement_id,p_path,trim(p_original_name),object_mime,object_size,auth.uid()) returning id into document_id;
  else
    insert into public.complaint_attachments(complaint_id,object_path,original_name,mime_type,size_bytes,uploaded_by) values(record_id,p_path,trim(p_original_name),object_mime,object_size,auth.uid()) returning id into document_id;
  end if;
  return jsonb_build_object('id',document_id,'scan_status','pending','size_bytes',object_size,'mime_type',object_mime);
end;
$$;

-- Only a trusted server-side scanner may record an inspection result.
-- The function does not perform scanning by itself.
create function public.record_attachment_scan(p_kind text,p_document_id uuid,p_result text) returns boolean
language plpgsql security definer set search_path='' as $$
declare affected integer;
begin
  if p_result is null or p_result not in ('clean','rejected') then raise exception 'Invalid scan result' using errcode='22023'; end if;
  if p_kind='service' then
    update public.service_documents set scan_status=p_result,scanned_at=now() where id=p_document_id and scan_status='pending' and exists(select 1 from storage.objects o where o.bucket_id='pamulang-demo-attachments' and o.name=service_documents.object_path);
  elsif p_kind='complaint' then
    update public.complaint_attachments set scan_status=p_result,scanned_at=now() where id=p_document_id and scan_status='pending' and exists(select 1 from storage.objects o where o.bucket_id='pamulang-demo-attachments' and o.name=complaint_attachments.object_path);
  else raise exception 'Invalid document kind' using errcode='22023'; end if;
  get diagnostics affected=row_count;
  return affected=1;
end;
$$;

-- Required documents must be registered and inspected before service verification.
create function public.validate_service_verification_documents() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.status='verified' and old.status is distinct from new.status then
    if exists(select 1 from public.service_requirements sr where sr.service_type_id=new.service_type_id and sr.required and not exists(select 1 from public.service_documents d where d.request_id=new.id and d.requirement_id=sr.id and d.scan_status='clean')) then
      raise exception 'Required documents are missing or awaiting inspection' using errcode='22023';
    end if;
  end if;
  return new;
end;
$$;
create trigger service_verify_documents before update of status on public.service_requests for each row execute function public.validate_service_verification_documents();

create trigger service_documents_audit after insert or update or delete on public.service_documents for each row execute function public.capture_audit_event();
create trigger complaint_attachments_audit after insert or update or delete on public.complaint_attachments for each row execute function public.capture_audit_event();

revoke all on function public.can_upload_demo_attachment(text),public.can_read_demo_attachment(text),public.register_demo_attachment(text,text,uuid),public.record_attachment_scan(text,uuid,text),public.validate_service_verification_documents() from public,anon,authenticated;
grant execute on function public.can_upload_demo_attachment(text),public.can_read_demo_attachment(text) to anon,authenticated;
grant execute on function public.register_demo_attachment(text,text,uuid) to authenticated;
grant execute on function public.record_attachment_scan(text,uuid,text) to service_role;

-- Use short-lived signed URLs for authorized downloads. Never make this bucket public.
-- Do not use upsert or expose service_role credentials in Vite environment variables.
-- A real scanner, upload rate limiting, orphan cleanup and retention policy must be configured before enabling uploads.
-- Official document issuance and digital signatures remain disabled.
commit;
