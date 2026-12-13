import { PGlite } from '@electric-sql/pglite';
import { readdir, readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';

const db = new PGlite();
const migrationDir = resolve('supabase/migrations');
const results = [];
try {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create schema storage;
    create table auth.users (
      id uuid primary key default gen_random_uuid(),
      email text unique,
      phone text,
      raw_user_meta_data jsonb not null default '{}'::jsonb,
      raw_app_meta_data jsonb not null default '{}'::jsonb,
      created_at timestamptz default now()
    );
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(coalesce(nullif(current_setting('request.jwt.claim.sub',true),''),nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub'),'')::uuid;
    $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb,'{}'::jsonb);
    $$;
    grant usage on schema public,auth,storage to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;
    create table storage.buckets (
      id text primary key,
      name text not null,
      public boolean default false,
      file_size_limit bigint,
      allowed_mime_types text[],
      created_at timestamptz default now(),
      updated_at timestamptz default now()
    );
    create table storage.objects (
      id uuid primary key default gen_random_uuid(),
      bucket_id text references storage.buckets(id),
      name text not null,
      owner uuid,
      owner_id text,
      metadata jsonb default '{}'::jsonb,
      created_at timestamptz default now(),
      updated_at timestamptz default now(),
      unique(bucket_id,name)
    );
    alter table storage.objects enable row level security;
    grant select,insert,update,delete on storage.objects to authenticated,service_role;
    grant select on storage.objects to anon;
    create function storage.foldername(name text) returns text[] language sql immutable as $$
      select case when strpos(name,'/')=0 then '{}'::text[] else string_to_array(regexp_replace(name,'/[^/]*$',''),'/') end;
    $$;
    create function storage.filename(name text) returns text language sql immutable as $$
      select regexp_replace(name,'^.*/','');
    $$;
    create function storage.extension(name text) returns text language sql immutable as $$
      select reverse(split_part(reverse(name),'.',1));
    $$;
  `);
  console.log('PASS: isolated PostgreSQL database initialized');
  const files = (await readdir(migrationDir)).filter(name=>name.endsWith('.sql')).sort();
  assert.ok(files.length>0,'No migrations found');
  for(const file of files){
    try{
      const sql=await readFile(resolve(migrationDir,file),'utf8');
      await db.exec(sql);
      results.push({file,status:'PASS'});
      console.log('PASS: '+file);
    }catch(error){
      results.push({file,status:'FAIL'});
      console.error('FAIL: '+file);
      console.error(JSON.stringify({message:error.message,code:error.code,detail:error.detail,hint:error.hint,position:error.position,where:error.where},null,2));
      throw error;
    }
  }
  const tables=await db.query(`select count(*)::integer as total from pg_catalog.pg_tables where schemaname='public'`);
  const policies=await db.query(`select count(*)::integer as total from pg_catalog.pg_policies where schemaname in ('public','storage')`);
  const functions=await db.query(`select count(*)::integer as total from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public'`);
  console.log(JSON.stringify({migrations:results.length,tables:tables.rows[0].total,rlsPolicies:policies.rows[0].total,functions:functions.rows[0].total},null,2));
  console.log('PASS: all migrations executed successfully');

  const citizenA='20000000-0000-4000-8000-000000000001';
  const citizenB='20000000-0000-4000-8000-000000000002';
  const officer='20000000-0000-4000-8000-000000000003';
  const head='20000000-0000-4000-8000-000000000004';
  const admin='20000000-0000-4000-8000-000000000005';
  const superAdmin='20000000-0000-4000-8000-000000000006';
  const villageA='10000000-0000-4000-8000-000000000001';
  const villageB='10000000-0000-4000-8000-000000000002';
  const tests=[];
  async function asUser(id,aal='aal1'){
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claims',$2,false)",[id,JSON.stringify({sub:id,aal,role:'authenticated'})]);
    await db.exec('set role authenticated');
  }
  async function test(name,fn){
    try{await fn();tests.push({name,status:'PASS'});console.log('PASS: '+name)}
    catch(e){tests.push({name,status:'FAIL'});console.error('FAIL: '+name+' | '+e.message);process.exitCode=1}
    finally{await db.exec('reset role')}
  }
  async function denied(sql,params=[]){
    await assert.rejects(()=>db.query(sql,params),e=>e.code==='42501');
  }
  async function scalar(sql,params=[]){const r=await db.query(sql,params);return Object.values(r.rows[0])[0]}
  for(const [id,name] of [[citizenA,'Test Citizen A'],[citizenB,'Test Citizen B'],[officer,'Test Officer'],[head,'Test Head'],[admin,'Test Admin'],[superAdmin,'Test Super Admin']]){
    await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3::jsonb)',[id,id+'@example.invalid',JSON.stringify({full_name:name})]);
  }
  for(const [id,role,village] of [[officer,'service_officer',villageA],[head,'village_head',villageA],[admin,'village_admin',villageB],[superAdmin,'super_admin',null]]){
    await db.query('insert into public.user_roles(user_id,role_code,village_id) values($1,$2,$3)',[id,role,village]);
  }
  const serviceId=await scalar('select id from public.service_types where village_id=$1 and active order by id limit 1',[villageA]);
  let requestId=null,queueId=null;
  await test('New users receive citizen role only',async()=>{
    assert.equal(Number(await scalar("select count(*) from public.user_roles where user_id=$1 and role_code='citizen'",[citizenA])),1);
    assert.equal(Number(await scalar('select count(*) from public.user_roles where user_id=$1',[citizenA])),1);
  });
  await test('Citizen cannot access administrative permission',async()=>{
    await asUser(citizenA);
    assert.equal(await scalar("select public.has_permission('admin.access',$1,null)",[villageA]),false);
  });
  await test('Citizen cannot directly insert privileged role',async()=>{
    await asUser(citizenA);
    await denied("insert into public.user_roles(user_id,role_code) values($1,'super_admin')",[citizenA]);
  });
  await test('Officer permission requires MFA',async()=>{
    await asUser(officer);
    assert.equal(await scalar("select public.has_permission('services.verify',$1,null)",[villageA]),false);
    await asUser(officer,'aal2');
    assert.equal(await scalar("select public.has_permission('services.verify',$1,null)",[villageA]),true);
  });
  await test('Officer cannot access another village',async()=>{
    await asUser(officer,'aal2');
    assert.equal(await scalar("select public.has_permission('services.verify',$1,null)",[villageB]),false);
  });
  await test('Citizen submits synthetic service request',async()=>{
    await asUser(citizenA);
    requestId=await scalar('select (public.submit_service_request($1,$2)).id',[serviceId,'Synthetic request for automated database validation.']);
    assert.ok(requestId);
  });
  await test('Citizen cannot read another citizen request',async()=>{
    assert.ok(requestId);await asUser(citizenB);
    assert.equal(Number(await scalar('select count(*) from public.service_requests where id=$1',[requestId])),0);
  });
  await test('Citizen cannot approve own service request',async()=>{
    assert.ok(requestId);await asUser(citizenA);
    await denied("select public.transition_service_request($1,'approved','Unauthorized approval')",[requestId]);
  });
  await test('Different village administrator cannot read request',async()=>{
    assert.ok(requestId);await asUser(admin,'aal2');
    assert.equal(Number(await scalar('select count(*) from public.service_requests where id=$1',[requestId])),0);
  });
  await test('Officer creates service queue',async()=>{
    assert.ok(requestId);await asUser(officer,'aal2');
    queueId=await scalar('select (public.create_service_queue($1)).id',[requestId]);
    assert.ok(queueId);
  });
  await test('Queue owner can view queue and notification',async()=>{
    assert.ok(queueId);await asUser(citizenA);
    assert.equal(Number(await scalar('select count(*) from public.queues where id=$1',[queueId])),1);
    assert.equal(Number(await scalar("select count(*) from public.notifications where event_key like 'queue:%'")),1);
  });
  await test('Other citizen cannot view queue or notifications',async()=>{
    assert.ok(queueId);await asUser(citizenB);
    assert.equal(Number(await scalar('select count(*) from public.queues where id=$1',[queueId])),0);
    assert.equal(Number(await scalar('select count(*) from public.notifications')),0);
  });
  await test('Officer calls and serves queue',async()=>{
    assert.ok(queueId);await asUser(officer,'aal2');
    await db.query("select public.transition_service_queue($1,'called','')",[queueId]);
    await db.query("select public.transition_service_queue($1,'served','')",[queueId]);
    assert.equal(await scalar('select status from public.queues where id=$1',[queueId]),'served');
  });
  await test('Citizen cannot access audit trail',async()=>{
    await asUser(citizenA);assert.equal(Number(await scalar('select count(*) from public.audit_logs')),0);
  });
  await test('Citizen cannot manage accounts',async()=>{
    await asUser(citizenA);await denied('select public.set_managed_user_active($1,false)',[citizenB]);
  });
  await test('Super admin with MFA can list users',async()=>{
    await asUser(superAdmin,'aal2');const result=await scalar('select public.list_managed_users()');assert.ok(result.total>=6);
  });
  await test('Super admin cannot assign another super admin',async()=>{
    await asUser(superAdmin,'aal2');await denied("select public.assign_managed_user_role($1,'super_admin',null,null)",[citizenB]);
  });
  await test('Super admin can assign scoped officer role',async()=>{
    await asUser(superAdmin,'aal2');const result=await scalar("select public.assign_managed_user_role($1,'service_officer',$2,null)",[citizenB,villageB]);assert.equal(result.role_code,'service_officer');
  });
  await test('Inactive accounts lose protected access',async()=>{
    await asUser(superAdmin,'aal2');await db.query('select public.set_managed_user_active($1,false)',[citizenB]);
    await asUser(citizenB,'aal2');assert.equal(await scalar('select public.is_active_user()'),false);assert.equal(await scalar("select public.has_permission('services.verify',$1,null)",[villageB]),false);
  });
  const budgetId=await scalar('select id from public.budgets where village_id=$1 and fiscal_year=2026 order by code limit 1',[villageB]);
  let transactionId=null;
  await test('Budget administrator can record realization within allocation',async()=>{
    await asUser(admin,'aal2');
    transactionId=await scalar("insert into public.budget_realizations(village_id,budget_id,transaction_date,amount,description,reference_label,published) values($1,$2,'2026-01-10',1000,'Synthetic validation transaction','TEST-BUDGET-01',false) returning id",[villageB,budgetId]);
    assert.ok(transactionId);
  });
  await test('Budget realization cannot exceed allocation',async()=>{
    await asUser(admin,'aal2');
    await assert.rejects(()=>db.query("insert into public.budget_realizations(village_id,budget_id,transaction_date,amount) values($1,$2,'2026-01-10',999999999999)",[villageB,budgetId]),e=>e.code==='22023');
  });
  await test('Budget transaction must match fiscal year',async()=>{
    await asUser(admin,'aal2');
    await assert.rejects(()=>db.query("insert into public.budget_realizations(village_id,budget_id,transaction_date,amount) values($1,$2,'2025-01-10',1000)",[villageB,budgetId]),e=>e.code==='22023');
  });
  await test('Allocation cannot be reduced below recorded realization',async()=>{
    await asUser(admin,'aal2');
    await assert.rejects(()=>db.query('update public.budgets set allocated_amount=0 where id=$1',[budgetId]),e=>e.code==='22023');
  });
  await test('Citizen cannot create budget transaction',async()=>{
    await asUser(citizenA);
    await denied("insert into public.budget_realizations(village_id,budget_id,transaction_date,amount) values($1,$2,'2026-01-10',1000)",[villageB,budgetId]);
  });
  await test('Internal budget transaction is hidden from public access',async()=>{
    assert.ok(transactionId);
    await db.exec('set role anon');
    assert.equal(Number(await scalar('select count(*) from public.budget_realizations where id=$1',[transactionId])),0);
  });
  await test('Public budget totals exclude unpublished and future transactions even for administrators',async()=>{
    await asUser(admin,'aal2');
    const actual=Number(await scalar('select realized_amount from public.public_budget_summary where id=$1',[budgetId]));
    const expected=Number(await scalar("select coalesce(sum(amount),0) from public.budget_realizations where budget_id=$1 and published and transaction_date<=(now() at time zone 'Asia/Jakarta')::date",[budgetId]));
    assert.equal(actual,expected);
  });
  let newRw=null,newRt=null;
  const otherRw=await scalar("select id from public.neighborhoods where village_id=$1 and kind='rw' limit 1",[villageA]);
  const occupiedRt=await scalar("select neighborhood_id from public.households where village_id=$1 and active limit 1",[villageB]);
  const importRows=[{family_key:'DEMO-IMPORT-001',address_label:'Alamat Simulasi Import',full_name:'Synthetic Import Alpha',birth_date:'1990-01-01',gender:'male',family_relationship:'head'},{family_key:'DEMO-IMPORT-001',address_label:'Alamat Simulasi Import',full_name:'Synthetic Import Beta',birth_date:'1992-01-01',gender:'female',family_relationship:'spouse'}];
  await test('Administrator creates RW and RT in authorized village',async()=>{
    await asUser(admin,'aal2');
    newRw=await scalar("select (public.save_neighborhood(null,$1,'rw','TEST-RW','RW Simulasi Test',null,true)).id",[villageB]);
    newRt=await scalar("select (public.save_neighborhood(null,$1,'rt','TEST-RT','RT Simulasi Test',$2,true)).id",[villageB,newRw]);
    assert.ok(newRw&&newRt);
  });
  await test('RT cannot reference RW from another village',async()=>{
    await asUser(admin,'aal2');
    await assert.rejects(()=>db.query("select public.save_neighborhood(null,$1,'rt','TEST-INVALID','Invalid RT',$2,true)",[villageB,otherRw]),e=>e.code==='22023');
  });
  await test('Citizen cannot create neighborhood',async()=>{
    await asUser(citizenA);await denied("select public.save_neighborhood(null,$1,'rw','DENIED','Unauthorized RW',null,true)",[villageB]);
  });
  await test('Occupied RT cannot be deactivated',async()=>{
    await asUser(admin,'aal2');
    const n=(await db.query('select * from public.neighborhoods where id=$1',[occupiedRt])).rows[0];
    await assert.rejects(()=>db.query('select public.save_neighborhood($1,$2,$3,$4,$5,$6,false)',[n.id,n.village_id,n.kind,n.code,n.name,n.parent_id]),e=>e.code==='22023');
  });
  await test('Population preview performs no writes',async()=>{
    assert.ok(newRt);await asUser(admin,'aal2');
    const result=await scalar('select public.import_demo_population($1,$2,$3::jsonb,true)',[villageB,newRt,JSON.stringify(importRows)]);
    assert.equal(result.residents,2);assert.equal(result.households,1);assert.equal(result.preview,true);
    assert.equal(Number(await scalar('select count(*) from public.residents where neighborhood_id=$1',[newRt])),0);
  });
  await test('Population import creates household and residents atomically',async()=>{
    assert.ok(newRt);await asUser(admin,'aal2');
    const result=await scalar('select public.import_demo_population($1,$2,$3::jsonb,false)',[villageB,newRt,JSON.stringify(importRows)]);
    assert.equal(result.residents,2);assert.equal(result.households,1);
    assert.equal(Number(await scalar('select count(*) from public.residents where neighborhood_id=$1',[newRt])),2);
    assert.equal(Number(await scalar('select count(*) from public.households where neighborhood_id=$1',[newRt])),1);
  });
  await test('Population import rejects existing duplicate residents',async()=>{
    await asUser(admin,'aal2');await assert.rejects(()=>db.query('select public.import_demo_population($1,$2,$3::jsonb,false)',[villageB,newRt,JSON.stringify(importRows)]),e=>e.code==='22023');
    assert.equal(Number(await scalar('select count(*) from public.residents where neighborhood_id=$1',[newRt])),2);
  });
  await test('Invalid population batch rolls back all writes',async()=>{
    await asUser(admin,'aal2');
    const invalid=[{...importRows[0],family_key:'DEMO-ROLLBACK',full_name:'Synthetic Rollback Alpha'},{...importRows[1],family_key:'DEMO-ROLLBACK',full_name:'Synthetic Rollback Beta',birth_date:'invalid'}];
    await assert.rejects(()=>db.query('select public.import_demo_population($1,$2,$3::jsonb,false)',[villageB,newRt,JSON.stringify(invalid)]),e=>e.code==='22023');
    assert.equal(Number(await scalar('select count(*) from public.households where neighborhood_id=$1',[newRt])),1);
    assert.equal(Number(await scalar('select count(*) from public.residents where neighborhood_id=$1',[newRt])),2);
  });
  await test('Citizen cannot import population records',async()=>{
    await asUser(citizenA);await denied('select public.import_demo_population($1,$2,$3::jsonb,true)',[villageB,newRt,JSON.stringify(importRows)]);
  });
  await test('Population import rejects unauthorized territory',async()=>{
    await asUser(admin,'aal2');await denied('select public.import_demo_population($1,$2,$3::jsonb,true)',[villageA,newRt,JSON.stringify(importRows)]);
  });
  const validGeoJSON={type:'FeatureCollection',features:[{type:'Feature',geometry:{type:'Point',coordinates:[106.74,-6.34]},properties:{name:'Fasilitas Simulasi GIS'}}]};
  let gisLayerId=null;
  await test('GIS administrator creates synthetic layer',async()=>{
    await asUser(admin,'aal2');gisLayerId=await scalar("insert into public.map_layers(village_id,code,name,category,geojson,published) values($1,'test_gis','Layer GIS Simulasi','education',$2::jsonb,false) returning id",[villageB,JSON.stringify(validGeoJSON)]);assert.ok(gisLayerId);
  });
  await test('GIS rejects out of range coordinates',async()=>{
    await asUser(admin,'aal2');const invalid=JSON.parse(JSON.stringify(validGeoJSON));invalid.features[0].geometry.coordinates=[181,-6.34];await assert.rejects(()=>db.query('update public.map_layers set geojson=$1::jsonb where id=$2',[JSON.stringify(invalid),gisLayerId]),e=>e.code==='22023');
  });
  await test('GIS rejects unsupported personal data fields',async()=>{
    await asUser(admin,'aal2');const invalid=JSON.parse(JSON.stringify(validGeoJSON));invalid.features[0].properties.private_identifier='SYNTHETIC-TEST';await assert.rejects(()=>db.query('update public.map_layers set geojson=$1::jsonb where id=$2',[JSON.stringify(invalid),gisLayerId]),e=>e.code==='22023');
  });
  await test('Population layer cannot contain individual point geometry',async()=>{
    await asUser(admin,'aal2');await assert.rejects(()=>db.query("update public.map_layers set category='population' where id=$1",[gisLayerId]),e=>e.code==='22023');
  });
  await test('Unpublished GIS layer is hidden from anonymous users',async()=>{
    await db.exec('set role anon');assert.equal(Number(await scalar('select count(*) from public.map_layers where id=$1',[gisLayerId])),0);
  });
  await test('Published GIS layer is visible to anonymous users',async()=>{
    await asUser(admin,'aal2');await db.query('update public.map_layers set published=true where id=$1',[gisLayerId]);await db.exec('reset role');await db.exec('set role anon');assert.equal(Number(await scalar('select count(*) from public.map_layers where id=$1',[gisLayerId])),1);
  });
  await test('Citizen cannot create GIS layers',async()=>{
    await asUser(citizenA);await denied("insert into public.map_layers(village_id,code,name,category) values($1,'denied_gis','Unauthorized GIS','education')",[villageB]);
  });
  await test('GIS administrator cannot create facilities in unauthorized village',async()=>{
    await asUser(admin,'aal2');await denied("insert into public.public_facilities(village_id,name,category,latitude,longitude) values($1,'Synthetic Unauthorized Facility','education',-6.34,106.74)",[villageA]);
  });
  const rtHead='20000000-0000-4000-8000-000000000007';
  const rwHead='20000000-0000-4000-8000-000000000008';
  for(const [id,name] of [[rtHead,'Synthetic RT Head'],[rwHead,'Synthetic RW Head']]){
    await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3::jsonb)',[id,id+'@example.invalid',JSON.stringify({full_name:name})]);
  }
  await db.query("insert into public.user_roles(user_id,role_code,village_id,neighborhood_id) values($1,'rt_head',$2,$3),($4,'rw_head',$2,$5)",[rtHead,villageB,newRt,rwHead,newRw]);
  const activitySql="select (public.save_community_activity(null,$1,$2,'Kerja Bakti Simulasi','Kerja Bakti',(now() at time zone 'Asia/Jakarta')::date,'Lokasi Simulasi','Kegiatan pengujian',20,'completed')).id";
  const reportSql="select (public.save_community_report(null,$1,$2,date_trunc('month',now() at time zone 'Asia/Jakarta')::date,'Laporan bulanan sintetis untuk pengujian.','Kendala simulasi','Rekomendasi simulasi')).id";
  let activityId=null,reportId=null;
  await test('Community activity requires MFA',async()=>{
    await asUser(rtHead);await denied(activitySql,[villageB,newRt]);
  });
  await test('RT head creates activity within assigned territory',async()=>{
    await asUser(rtHead,'aal2');activityId=await scalar(activitySql,[villageB,newRt]);assert.ok(activityId);
  });
  await test('RT head cannot create activity outside assigned territory',async()=>{
    await asUser(rtHead,'aal2');await denied(activitySql,[villageB,occupiedRt]);
  });
  await test('RW head can read activities of subordinate RT',async()=>{
    await asUser(rwHead,'aal2');assert.equal(Number(await scalar('select count(*) from public.community_activities where id=$1',[activityId])),1);
  });
  await test('Citizen cannot read private community activities',async()=>{
    await asUser(citizenA);assert.equal(Number(await scalar('select count(*) from public.community_activities where id=$1',[activityId])),0);
  });
  await test('RT head can export scoped aggregate statistics',async()=>{
    await asUser(rtHead,'aal2');const result=await scalar('select public.get_dashboard_summary($1,$2)',[villageB,newRt]);assert.equal(result.can_export,true);assert.equal(Number(result.population.residents),2);
  });
  await test('RT head cannot export statistics of another RT',async()=>{
    await asUser(rtHead,'aal2');await denied('select public.get_dashboard_summary($1,$2)',[villageB,occupiedRt]);
  });
  await test('RT head creates monthly draft report',async()=>{
    await asUser(rtHead,'aal2');reportId=await scalar(reportSql,[villageB,newRt]);assert.ok(reportId);
  });
  await test('Duplicate monthly report is rejected',async()=>{
    await asUser(rtHead,'aal2');await assert.rejects(()=>db.query(reportSql,[villageB,newRt]),e=>e.code==='23505');
  });
  await test('Village reviewer cannot read unsubmitted draft',async()=>{
    await asUser(admin,'aal2');assert.equal(Number(await scalar('select count(*) from public.community_reports where id=$1',[reportId])),0);
  });
  await test('RT head submits monthly report',async()=>{
    await asUser(rtHead,'aal2');assert.equal(await scalar("select (public.transition_community_report($1,'submitted','')).status",[reportId]),'submitted');
  });
  await test('RT head cannot approve own monthly report',async()=>{
    await asUser(rtHead,'aal2');await denied("select public.transition_community_report($1,'approved','')",[reportId]);
  });
  await test('Reviewer from another village cannot read or approve report',async()=>{
    await asUser(head,'aal2');assert.equal(Number(await scalar('select count(*) from public.community_reports where id=$1',[reportId])),0);await denied("select public.transition_community_report($1,'approved','')",[reportId]);
  });
  await test('Village reviewer requests revision with required note',async()=>{
    await asUser(admin,'aal2');await assert.rejects(()=>db.query("select public.transition_community_report($1,'needs_revision','')",[reportId]),e=>e.code==='22023');assert.equal(await scalar("select (public.transition_community_report($1,'needs_revision','Lengkapi ringkasan kegiatan')).status",[reportId]),'needs_revision');
  });
  await test('RT head revises and resubmits monthly report',async()=>{
    await asUser(rtHead,'aal2');await db.query("select public.save_community_report($1,$2,$3,date_trunc('month',now() at time zone 'Asia/Jakarta')::date,'Ringkasan laporan sintetis telah diperbarui.','','')",[reportId,villageB,newRt]);assert.equal(await scalar("select (public.transition_community_report($1,'submitted','')).status",[reportId]),'submitted');
  });
  await test('Authorized village reviewer approves monthly report',async()=>{
    await asUser(admin,'aal2');assert.equal(await scalar("select (public.transition_community_report($1,'approved','Laporan simulasi diterima')).status",[reportId]),'approved');
  });
  await test('Approved monthly report cannot be edited by RT head',async()=>{
    await asUser(rtHead,'aal2');await denied("select public.save_community_report($1,$2,$3,date_trunc('month',now() at time zone 'Asia/Jakarta')::date,'Unauthorized modification of approved report.','','')",[reportId,villageB,newRt]);
  });
  let approvedKnowledgeId=null,draftKnowledgeId=null,complaintId=null;
  await test('Create approved and draft AI knowledge fixtures',async()=>{
    approvedKnowledgeId=await scalar("insert into public.ai_knowledge_base(village_id,title,category,content,source_url,status,reviewed_by,reviewed_at) values($1,'Validasi aeropamulang','Informasi umum','Aeropamulang merupakan informasi demonstrasi untuk pengujian pencarian referensi publik.','https://example.invalid/demo','approved',$2,now()) returning id",[villageA,superAdmin]);
    draftKnowledgeId=await scalar("insert into public.ai_knowledge_base(village_id,title,category,content,source_url,status) values($1,'Draft aeropamulang','Informasi umum','Aeropamulang merupakan draft yang belum disetujui.','https://example.invalid/draft','draft') returning id",[villageA]);
    assert.ok(approvedKnowledgeId&&draftKnowledgeId);
  });
  await test('Anonymous AI search returns approved reference and excerpt',async()=>{
    await db.exec('set role anon');const result=await db.query("select * from public.search_public_knowledge('aeropamulang',$1,5)",[villageA]);assert.equal(result.rows.length,1);assert.equal(result.rows[0].id,approvedKnowledgeId);assert.ok(result.rows[0].excerpt.toLowerCase().includes('aeropamulang'));assert.equal(result.rows[0].source_url,'https://example.invalid/demo');
  });
  await test('AI search excludes unpublished knowledge',async()=>{
    await db.exec('set role anon');assert.equal(Number(await scalar("select count(*) from public.search_public_knowledge('aeropamulang',null,10) where id=$1",[draftKnowledgeId])),0);
  });
  await test('AI search respects selected village scope',async()=>{
    await db.exec('set role anon');assert.equal(Number(await scalar("select count(*) from public.search_public_knowledge('aeropamulang',$1,5)",[villageB])),0);
  });
  await test('AI search rejects invalid query and excessive limit',async()=>{
    await db.exec('set role anon');await assert.rejects(()=>db.query("select public.search_public_knowledge('a',null,5)"),e=>e.code==='22023');await assert.rejects(()=>db.query("select public.search_public_knowledge('aeropamulang',null,11)"),e=>e.code==='22023');
  });
  await test('AI search returns no fabricated reference for unknown query',async()=>{
    await db.exec('set role anon');assert.equal(Number(await scalar("select count(*) from public.search_public_knowledge('unknownfixturexyz',null,5)")),0);
  });
  await test('Citizen submits synthetic complaint for assignment',async()=>{
    await asUser(citizenA);complaintId=await scalar("select (public.submit_complaint($1,'Jalan Rusak','Pengaduan simulasi','Pengaduan sintetis untuk validasi penugasan petugas.')).id",[villageA]);assert.ok(complaintId);
  });
  await test('Authorized officer lists eligible complaint assignees',async()=>{
    await asUser(officer,'aal2');const result=await db.query('select * from public.list_complaint_assignees($1)',[complaintId]);assert.ok(result.rows.some(r=>r.id===officer));assert.ok(!result.rows.some(r=>[citizenA,citizenB,admin,superAdmin].includes(r.id)));
  });
  await test('Complaint assignee directory requires MFA',async()=>{
    await asUser(officer);await denied('select public.list_complaint_assignees($1)',[complaintId]);
  });
  await test('Citizen cannot access complaint assignee directory',async()=>{
    await asUser(citizenA);await denied('select public.list_complaint_assignees($1)',[complaintId]);
  });
  await test('Different village administrator cannot list complaint assignees',async()=>{
    await asUser(admin,'aal2');await denied('select public.list_complaint_assignees($1)',[complaintId]);
  });
  await test('Authorized officer assigns complaint and updates priority',async()=>{
    await asUser(officer,'aal2');await db.query("select public.manage_complaint_assignment($1,$2,'high','Penugasan simulasi')",[complaintId,officer]);const result=(await db.query('select assigned_to,priority from public.complaints where id=$1',[complaintId])).rows[0];assert.equal(result.assigned_to,officer);assert.equal(result.priority,'high');
  });
  await test('Citizen cannot change complaint assignment',async()=>{
    await asUser(citizenA);await denied("select public.manage_complaint_assignment($1,$2,'urgent','Unauthorized assignment')",[complaintId,officer]);
  });
  console.log(JSON.stringify({securityTests:tests.length,passed:tests.filter(t=>t.status==='PASS').length,failed:tests.filter(t=>t.status==='FAIL').length},null,2));
}catch(error){
  console.error('Database validation failed: '+error.message);
  process.exitCode=1;
}finally{
  await db.close();
}
