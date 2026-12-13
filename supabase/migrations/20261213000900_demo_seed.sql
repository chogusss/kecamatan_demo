begin;

-- Synthetic demonstration data. Not official Pamulang records.
-- No authentication accounts, passwords, personal identity numbers or actual addresses are seeded.

insert into public.villages(id,code,name,district,municipality,active,is_demo) values
('10000000-0000-4000-8000-000000000001','DEMO-PAM-01','Kelurahan Simulasi A','Pamulang (Simulasi)','Tangerang Selatan (Simulasi)',true,true),
('10000000-0000-4000-8000-000000000002','DEMO-PAM-02','Kelurahan Simulasi B','Pamulang (Simulasi)','Tangerang Selatan (Simulasi)',true,true)
on conflict(id) do nothing;

-- Three RW and four RT in each RW per demonstration village.
do $$
declare v record; rw_id uuid; rw_num integer; rt_num integer;
begin
  for v in select id from public.villages where code in ('DEMO-PAM-01','DEMO-PAM-02') and is_demo loop
    for rw_num in 1..3 loop
      select id into rw_id from public.neighborhoods where village_id=v.id and kind='rw' and code=lpad(rw_num::text,3,'0');
      if rw_id is null then
        insert into public.neighborhoods(village_id,kind,code,name) values(v.id,'rw',lpad(rw_num::text,3,'0'),'RW '||lpad(rw_num::text,3,'0')||' Simulasi') returning id into rw_id;
      end if;
      for rt_num in 1..4 loop
        insert into public.neighborhoods(village_id,kind,code,name,parent_id) values(v.id,'rt',lpad(rt_num::text,3,'0'),'RT '||lpad(rt_num::text,3,'0')||' Simulasi',rw_id) on conflict do nothing;
      end loop;
    end loop;
  end loop;
end;
$$;

-- Active demonstration catalogue. Processing estimates are illustrative, not official SLAs.
insert into public.service_types(village_id,slug,name,category,description,procedure_text,sla_days,fee_rupiah,active,is_demo)
select v.id,s.slug,s.name,s.category,'Layanan simulasi untuk pengujian Pamulang Digital. Bukan layanan resmi pemerintah.','Ajukan permohonan sintetis, tunggu verifikasi, ikuti revisi apabila diperlukan, kemudian lihat status penyelesaian.',s.sla,0,true,true
from public.villages v cross join (values
('surat-pengantar','Simulasi Surat Pengantar','Administrasi',2),
('surat-domisili','Simulasi Surat Domisili','Domisili',3),
('surat-keterangan-usaha','Simulasi Surat Keterangan Usaha','Usaha',3),
('surat-keterangan-umum','Simulasi Surat Keterangan Umum','Umum',2),
('konsultasi-kependudukan','Simulasi Konsultasi Kependudukan','Kependudukan',2),
('konsultasi-bantuan-sosial','Simulasi Konsultasi Bantuan Sosial','Sosial',3)
) as s(slug,name,category,sla)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo
on conflict(village_id,slug) do nothing;

-- Optional synthetic attachments allow workflow testing before a scanner is configured.
insert into public.service_requirements(service_type_id,name,description,required,sort_order)
select s.id,'Dokumen contoh sintetis','Opsional untuk pengujian. Jangan unggah KTP, KK, atau dokumen pribadi asli.',false,1
from public.service_types s join public.villages v on v.id=s.village_id
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and not exists(select 1 from public.service_requirements r where r.service_type_id=s.id and r.name='Dokumen contoh sintetis');

-- Synthetic population records: no actual citizen identities.
do $$
declare n record; household_id_value uuid; household_num integer; member_num integer; household_ref text; resident_ref text; v_code text;
begin
  for n in select rt.id,rt.village_id,rt.code,rw.code as rw_code,v.code as village_code from public.neighborhoods rt join public.neighborhoods rw on rw.id=rt.parent_id join public.villages v on v.id=rt.village_id where rt.kind='rt' and v.code in ('DEMO-PAM-01','DEMO-PAM-02') loop
    v_code:=n.village_code;
    for household_num in 1..5 loop
      household_ref:='DEMO-KK-'||v_code||'-'||n.rw_code||'-'||n.code||'-'||household_num::text;
      insert into public.households(village_id,neighborhood_id,reference_number,address_label,is_demo) values(n.village_id,n.id,household_ref,'Blok Simulasi '||n.rw_code||'/'||n.code||' Unit '||household_num::text,true) on conflict(reference_number) do nothing;
      select id into household_id_value from public.households where reference_number=household_ref;
      for member_num in 1..3 loop
        resident_ref:='DEMO-PDD-'||v_code||'-'||n.rw_code||'-'||n.code||'-'||household_num::text||'-'||member_num::text;
        insert into public.residents(village_id,neighborhood_id,household_id,reference_number,full_name,birth_date,gender,family_relationship,education,occupation,marital_status,is_demo)
        values(n.village_id,n.id,household_id_value,resident_ref,'Warga Simulasi '||n.rw_code||'-'||n.code||'-'||household_num::text||'-'||member_num::text,
        case member_num when 1 then date '1980-01-01'+household_num*173 when 2 then date '1985-01-01'+household_num*151 else date '2010-01-01'+household_num*137 end,
        case when member_num=2 or (member_num=3 and household_num%2=0) then 'female' else 'male' end,
        case member_num when 1 then 'head' when 2 then 'spouse' else 'child' end,
        case when member_num=3 then 'SMP' else 'SMA' end,
        case when member_num=3 then 'Pelajar' when household_num%2=0 then 'Wiraswasta' else 'Karyawan' end,
        case when member_num=3 then 'single' else 'married' end,true)
        on conflict(reference_number) do nothing;
      end loop;
    end loop;
  end loop;
end;
$$;

-- Public demonstration CMS content.
insert into public.cms_entries(village_id,kind,slug,title,summary,body,seo_title,seo_description,status,published_at,is_demo)
select v.id,c.kind,c.slug,c.title,c.summary,c.body,c.title,c.summary,'published',now(),true
from public.villages v cross join (values
('news','peluncuran-portal-simulasi','Portal Pamulang Digital Memasuki Tahap Pengujian','Informasi pengembangan portal digital simulasi.','Portal ini digunakan untuk mendemonstrasikan layanan administrasi digital, pengaduan masyarakat, dan transparansi wilayah. Seluruh data pada modul simulasi bukan data resmi pemerintah.'),
('announcement','pengumuman-data-simulasi','Pemberitahuan Penggunaan Data Sintetis','Gunakan data contoh selama pengujian.','Pengguna tidak diperkenankan memasukkan NIK, nomor KK, dokumen identitas, atau informasi pribadi warga yang sebenarnya.'),
('event','sosialisasi-layanan-digital','Agenda Simulasi Sosialisasi Layanan Digital','Contoh agenda edukasi penggunaan portal.','Agenda ini merupakan contoh konten CMS dan bukan undangan kegiatan pemerintah yang sebenarnya.'),
('faq','apakah-layanan-resmi','Apakah portal ini menyediakan layanan resmi?','Informasi mengenai status portal.','Belum. Portal Pamulang Digital berada dalam mode demonstrasi dan belum terhubung dengan sistem administrasi pemerintah.'),
('profile','tentang-wilayah-simulasi','Profil Wilayah Simulasi','Contoh profil administrasi wilayah.','Wilayah ini sengaja dibuat untuk pengujian isolasi akses antarwilayah dan fitur administrasi digital.')
) as c(kind,slug,title,summary,body)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo on conflict(village_id,kind,slug) do nothing;

-- Synthetic budgets and realizations.
insert into public.budgets(village_id,fiscal_year,code,title,category,allocated_amount,description,source_label,source_date,published,is_demo)
select v.id,2026,b.code,b.title,b.category,b.amount,'Contoh anggaran fiktif untuk demonstrasi dashboard.','Data sintetis Pamulang Digital',date '2026-01-01',true,true
from public.villages v cross join (values
('DEMO-B01','Pemeliharaan Infrastruktur','Infrastruktur',500000000::numeric),
('DEMO-B02','Pemberdayaan Masyarakat','Pemberdayaan',250000000::numeric),
('DEMO-B03','Pengelolaan Lingkungan','Lingkungan',180000000::numeric),
('DEMO-B04','Digitalisasi Pelayanan','Pelayanan',120000000::numeric)
) as b(code,title,category,amount)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo on conflict(village_id,fiscal_year,code) do nothing;

insert into public.budget_realizations(village_id,budget_id,transaction_date,amount,description,reference_label,published,is_demo)
select b.village_id,b.id,make_date(2026,m.month_number,15),round(b.allocated_amount*m.ratio,2),'Realisasi sintetis periode simulasi','DEMO-REAL-'||m.month_number::text,true,true
from public.budgets b join public.villages v on v.id=b.village_id cross join (values (7,0.08::numeric),(8,0.10::numeric),(9,0.12::numeric),(10,0.15::numeric),(11,0.18::numeric),(12,0.07::numeric)) as m(month_number,ratio)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and b.fiscal_year=2026 and not exists(select 1 from public.budget_realizations r where r.budget_id=b.id and r.reference_label='DEMO-REAL-'||m.month_number::text);

insert into public.development_projects(village_id,code,title,description,category,location_label,planned_start,planned_end,allocated_amount,status,progress,published,is_demo)
select v.id,p.code,p.title,'Program pembangunan fiktif untuk demonstrasi.',p.category,'Lokasi Simulasi',date '2026-07-01',date '2026-12-31',p.amount,p.status,p.progress,true,true
from public.villages v cross join (values
('DEMO-P01','Perbaikan Jalan Lingkungan','Infrastruktur',150000000::numeric,'in_progress',75),
('DEMO-P02','Peningkatan Saluran Drainase','Lingkungan',90000000::numeric,'in_progress',60),
('DEMO-P03','Revitalisasi Taman Warga','Fasilitas Umum',70000000::numeric,'completed',100),
('DEMO-P04','Pusat Pelayanan Digital','Pelayanan',100000000::numeric,'planned',0)
) as p(code,title,category,amount,status,progress)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo on conflict(village_id,code) do nothing;

-- Fictional business directory. No real merchant contacts or endorsements.
insert into public.businesses(village_id,slug,name,category,description,location_label,consent_confirmed,moderation_status,published,is_demo)
select v.id,b.slug,b.name,b.category,'Usaha fiktif untuk demonstrasi direktori UMKM.','Zona Usaha Simulasi',true,'approved',true,true
from public.villages v cross join (values
('demo-kuliner','Dapur Simulasi','Kuliner'),
('demo-kerajinan','Kriya Simulasi','Kerajinan'),
('demo-fashion','Busana Simulasi','Fashion'),
('demo-teknologi','Studio Digital Simulasi','Teknologi')
) as b(slug,name,category)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo on conflict(village_id,slug) do nothing;

insert into public.business_products(village_id,business_id,name,description,price_rupiah,available,published,is_demo)
select b.village_id,b.id,'Produk Contoh '||b.category,'Produk fiktif. Tidak dapat dibeli melalui portal.',25000,true,true,true
from public.businesses b join public.villages v on v.id=b.village_id where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and not exists(select 1 from public.business_products p where p.business_id=b.id and p.name='Produk Contoh '||b.category);

-- Empty synthetic map layers. Do not invent administrative boundaries or hazard maps.
insert into public.map_layers(village_id,code,name,category,description,color,source_label,published,is_demo)
select v.id,l.code,l.name,l.category,'Layer simulasi kosong hingga geometri yang sesuai ditambahkan.',l.color,'Data sintetis',true,true
from public.villages v cross join (values
('demo_boundary','Batas Wilayah Simulasi','boundary','#047857'),
('demo_facilities','Fasilitas Simulasi','infrastructure','#2563EB'),
('demo_business','UMKM Simulasi','business','#D97706'),
('demo_development','Pembangunan Simulasi','development','#7C3AED')
) as l(code,name,category,color)
where v.code in ('DEMO-PAM-01','DEMO-PAM-02') and v.is_demo on conflict(village_id,code) do nothing;

-- Service requests, complaints, notifications and satisfaction surveys are generated
-- through real authenticated test workflows. Never create default administrative credentials.
commit;
