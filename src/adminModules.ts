export type AdminColumn = { key: string; label: string; format?: 'date' | 'currency' | 'status' | 'boolean' | 'percent' | 'number' }
export type AdminField = { key: string; label: string; type: 'text' | 'textarea' | 'number' | 'date' | 'select' | 'checkbox' | 'url' | 'json'; required?: boolean; options?: string[]; default?: string | number | boolean; min?: number; max?: number; maxLength?: number }
export type AdminModule = { title: string; description: string; table: string; permission: string; writePermission?: string; columns: AdminColumn[]; fields?: AdminField[]; orderBy: string; ascending?: boolean; scope: 'village' | 'global'; filter?: { key: string; value: string }; workflow?: 'service' | 'complaint' | 'cms' | 'project' | 'business' | 'population' | 'ai'; note?: string }

export const adminModules: Record<string, AdminModule> = {
  penduduk: {
    title: 'Data penduduk', description: 'Kelola data kependudukan sintetis berdasarkan cakupan wilayah.', table: 'residents', permission: 'population.read', writePermission: 'population.manage', scope: 'village', orderBy: 'created_at', workflow: 'population',
    columns: [{key:'reference_number',label:'Nomor referensi'},{key:'full_name',label:'Nama'},{key:'gender',label:'Jenis kelamin',format:'status'},{key:'birth_date',label:'Tanggal lahir',format:'date'},{key:'occupation',label:'Pekerjaan'},{key:'status',label:'Status',format:'status'}],
    fields: [{key:'full_name',label:'Nama simulasi',type:'text',required:true,maxLength:120},{key:'birth_date',label:'Tanggal lahir',type:'date',required:true},{key:'gender',label:'Jenis kelamin',type:'select',required:true,options:['male','female','unspecified']},{key:'family_relationship',label:'Hubungan keluarga',type:'select',required:true,options:['head','spouse','child','parent','other']},{key:'education',label:'Pendidikan',type:'text',maxLength:120},{key:'occupation',label:'Pekerjaan',type:'text',maxLength:120},{key:'marital_status',label:'Status perkawinan',type:'select',options:['single','married','divorced','widowed','unspecified']}]
  },
  keluarga: {
    title:'Data keluarga',description:'Kelola keluarga dan rumah tangga simulasi.',table:'households',permission:'population.read',writePermission:'population.manage',scope:'village',orderBy:'created_at',
    columns:[{key:'reference_number',label:'Referensi keluarga'},{key:'address_label',label:'Alamat simulasi'},{key:'active',label:'Aktif',format:'boolean'},{key:'created_at',label:'Terdaftar',format:'date'}],
    fields:[{key:'address_label',label:'Alamat simulasi',type:'textarea',required:true,maxLength:300}]
  },
  'rt-rw': {
    title:'RT dan RW',description:'Struktur lingkungan administratif dan cakupan wilayah.',table:'neighborhoods',permission:'neighborhoods.manage',scope:'village',orderBy:'code',ascending:true,
    columns:[{key:'code',label:'Kode'},{key:'name',label:'Nama lingkungan'},{key:'kind',label:'Jenis',format:'status'},{key:'active',label:'Aktif',format:'boolean'}],note:'Perubahan struktur wilayah memerlukan operasi backend yang terkontrol.'
  },
  layanan: {
    title:'Permohonan pelayanan',description:'Pemeriksaan dan tindak lanjut permohonan warga.',table:'service_requests',permission:'services.read',scope:'village',orderBy:'created_at',workflow:'service',
    columns:[{key:'ticket_number',label:'Nomor tiket'},{key:'purpose',label:'Keperluan'},{key:'status',label:'Status',format:'status'},{key:'submitted_at',label:'Diajukan',format:'date'},{key:'due_at',label:'Target selesai',format:'date'}]
  },
  'katalog-layanan': {
    title:'Katalog pelayanan',description:'Kelola jenis pelayanan, prosedur, biaya, dan target penyelesaian layanan demonstrasi.',table:'service_types',permission:'services.manage',writePermission:'services.manage',scope:'village',orderBy:'name',ascending:true,
    columns:[{key:'name',label:'Nama pelayanan'},{key:'category',label:'Kategori'},{key:'sla_days',label:'SLA (hari)',format:'number'},{key:'fee_rupiah',label:'Biaya',format:'currency'},{key:'active',label:'Aktif',format:'boolean'},{key:'updated_at',label:'Diperbarui',format:'date'}],
    fields:[{key:'slug',label:'Slug pelayanan',type:'text',required:true,maxLength:160},{key:'name',label:'Nama pelayanan',type:'text',required:true,maxLength:160},{key:'category',label:'Kategori',type:'select',required:true,options:['Administrasi','Kependudukan','Domisili','Sosial','Usaha','Umum']},{key:'description',label:'Deskripsi pelayanan',type:'textarea',maxLength:5000},{key:'procedure_text',label:'Prosedur pelayanan simulasi',type:'textarea',maxLength:10000},{key:'sla_days',label:'Target penyelesaian (hari kalender)',type:'number',min:1,max:365},{key:'fee_rupiah',label:'Biaya pelayanan (Rp)',type:'number',min:0,default:0},{key:'external_url',label:'URL layanan eksternal',type:'url'},{key:'active',label:'Aktifkan pelayanan',type:'checkbox',default:false}],
    note:'Jenis pelayanan baru berstatus nonaktif secara default. Seluruh prosedur, biaya dan target penyelesaian merupakan informasi demonstrasi, bukan SOP resmi pemerintah.'
  },
  'template-surat': {
    title:'Template surat',description:'Kelola template dokumen simulasi. Tidak menerbitkan surat resmi.',table:'letter_templates',permission:'services.manage',writePermission:'services.manage',scope:'village',orderBy:'created_at',
    columns:[{key:'title',label:'Nama template'},{key:'version',label:'Versi',format:'number'},{key:'active',label:'Aktif',format:'boolean'},{key:'updated_at',label:'Diperbarui',format:'date'}],
    fields:[{key:'title',label:'Nama template',type:'text',required:true,maxLength:160},{key:'body',label:'Isi template simulasi',type:'textarea',required:true,maxLength:30000},{key:'active',label:'Aktif',type:'checkbox',default:false}]
  },
  pengaduan: {
    title:'Pengaduan masyarakat',description:'Verifikasi, prioritaskan, dan tangani pengaduan simulasi.',table:'complaints',permission:'complaints.read',scope:'village',orderBy:'created_at',workflow:'complaint',
    columns:[{key:'ticket_number',label:'Nomor tiket'},{key:'title',label:'Judul'},{key:'category',label:'Kategori'},{key:'priority',label:'Prioritas',format:'status'},{key:'status',label:'Status',format:'status'},{key:'created_at',label:'Tanggal',format:'date'}]
  },
  antrean: {
    title:'Antrean pelayanan',description:'Monitoring antrean pelayanan berdasarkan wilayah.',table:'queues',permission:'services.read',scope:'village',orderBy:'queue_date',
    columns:[{key:'queue_number',label:'Nomor antrean',format:'number'},{key:'queue_date',label:'Tanggal',format:'date'},{key:'status',label:'Status',format:'status'}],note:'Penomoran dan perubahan status antrean dikelola melalui workflow backend yang terotorisasi.'
  },
  peta: {
    title:'Layer peta wilayah',description:'Kelola layer GeoJSON dan visibilitas peta simulasi.',table:'map_layers',permission:'gis.manage',writePermission:'gis.manage',scope:'village',orderBy:'name',ascending:true,
    columns:[{key:'code',label:'Kode'},{key:'name',label:'Nama layer'},{key:'category',label:'Kategori'},{key:'published',label:'Publikasi',format:'boolean'},{key:'updated_at',label:'Diperbarui',format:'date'}],
    fields:[{key:'code',label:'Kode layer',type:'text',required:true,maxLength:80},{key:'name',label:'Nama layer',type:'text',required:true,maxLength:120},{key:'category',label:'Kategori',type:'select',required:true,options:['boundary','population','education','health','religion','infrastructure','business','environment','flood','complaints_aggregate','development']},{key:'description',label:'Deskripsi',type:'textarea',maxLength:3000},{key:'geojson',label:'GeoJSON sintetis',type:'json',required:true,default:'{"type":"FeatureCollection","features":[]}'},{key:'color',label:'Warna HEX',type:'text',default:'#047857'},{key:'source_label',label:'Sumber',type:'text',default:'Data simulasi'},{key:'visible_by_default',label:'Tampilkan secara default',type:'checkbox',default:false},{key:'published',label:'Publikasikan',type:'checkbox',default:false}]
  },
  'fasilitas-publik': {
    title:'Fasilitas publik',description:'Kelola lokasi, kategori, koordinat, dan publikasi fasilitas simulasi.',table:'public_facilities',permission:'gis.manage',writePermission:'gis.manage',scope:'village',orderBy:'name',ascending:true,
    columns:[{key:'name',label:'Nama fasilitas'},{key:'category',label:'Kategori',format:'status'},{key:'address_label',label:'Alamat'},{key:'latitude',label:'Latitude'},{key:'longitude',label:'Longitude'},{key:'published',label:'Publikasi',format:'boolean'}],
    fields:[{key:'name',label:'Nama fasilitas simulasi',type:'text',required:true,maxLength:160},{key:'category',label:'Kategori fasilitas',type:'select',required:true,options:['government','education','health','religion','transport','recreation','infrastructure','emergency','other']},{key:'address_label',label:'Alamat simulasi',type:'textarea',maxLength:500},{key:'description',label:'Deskripsi',type:'textarea',maxLength:3000},{key:'latitude',label:'Latitude',type:'number',required:true,min:-90,max:90},{key:'longitude',label:'Longitude',type:'number',required:true,min:-180,max:180},{key:'source_label',label:'Sumber informasi',type:'text',default:'Data simulasi'},{key:'source_date',label:'Tanggal sumber',type:'date'},{key:'published',label:'Publikasikan pada peta',type:'checkbox',default:false}],
    note:'Gunakan koordinat dan informasi sintetis. Dilarang memasukkan lokasi rumah warga atau data geografis pribadi.'
  },
  anggaran: {
    title:'Anggaran wilayah',description:'Pengelolaan pagu anggaran dan transparansi program simulasi.',table:'budgets',permission:'budgets.manage',writePermission:'budgets.manage',scope:'village',orderBy:'fiscal_year',
    columns:[{key:'fiscal_year',label:'Tahun',format:'number'},{key:'code',label:'Kode'},{key:'title',label:'Program'},{key:'category',label:'Kategori'},{key:'allocated_amount',label:'Pagu',format:'currency'},{key:'published',label:'Publikasi',format:'boolean'}],
    fields:[{key:'fiscal_year',label:'Tahun anggaran',type:'number',required:true,min:2000,max:2100,default:2026},{key:'code',label:'Kode program',type:'text',required:true,maxLength:60},{key:'title',label:'Nama program',type:'text',required:true,maxLength:200},{key:'category',label:'Kategori',type:'text',required:true,maxLength:120},{key:'allocated_amount',label:'Pagu anggaran (Rp)',type:'number',required:true,min:0},{key:'description',label:'Deskripsi',type:'textarea',maxLength:5000},{key:'source_label',label:'Sumber data',type:'text',default:'Data simulasi'},{key:'source_date',label:'Tanggal sumber',type:'date'},{key:'published',label:'Publikasikan',type:'checkbox',default:false}]
  },
  pembangunan: {
    title:'Pembangunan wilayah',description:'Monitoring program, progres, dan status pembangunan.',table:'development_projects',permission:'projects.manage',writePermission:'projects.manage',scope:'village',orderBy:'created_at',workflow:'project',
    columns:[{key:'code',label:'Kode'},{key:'title',label:'Program'},{key:'allocated_amount',label:'Anggaran',format:'currency'},{key:'progress',label:'Progres',format:'percent'},{key:'status',label:'Status',format:'status'},{key:'published',label:'Publikasi',format:'boolean'}],
    fields:[{key:'code',label:'Kode proyek',type:'text',required:true,maxLength:60},{key:'title',label:'Nama proyek',type:'text',required:true,maxLength:200},{key:'description',label:'Deskripsi',type:'textarea',maxLength:10000},{key:'category',label:'Kategori',type:'text',default:'Infrastruktur'},{key:'location_label',label:'Lokasi simulasi',type:'text',maxLength:300},{key:'latitude',label:'Latitude (opsional)',type:'number',min:-90,max:90},{key:'longitude',label:'Longitude (opsional)',type:'number',min:-180,max:180},{key:'planned_start',label:'Rencana mulai',type:'date'},{key:'planned_end',label:'Rencana selesai',type:'date'},{key:'allocated_amount',label:'Anggaran (Rp)',type:'number',min:0,default:0},{key:'published',label:'Publikasikan',type:'checkbox',default:false}]
  },
  umkm: {
    title:'Direktori UMKM',description:'Pengelolaan direktori, persetujuan, dan publikasi usaha simulasi.',table:'businesses',permission:'businesses.manage',writePermission:'businesses.manage',scope:'village',orderBy:'created_at',workflow:'business',
    columns:[{key:'name',label:'Nama usaha'},{key:'category',label:'Kategori'},{key:'moderation_status',label:'Moderasi',format:'status'},{key:'consent_confirmed',label:'Persetujuan',format:'boolean'},{key:'published',label:'Publikasi',format:'boolean'}],
    fields:[{key:'slug',label:'Slug',type:'text',required:true,maxLength:160},{key:'name',label:'Nama usaha',type:'text',required:true,maxLength:160},{key:'category',label:'Kategori',type:'select',required:true,options:['Kuliner','Fashion','Kerajinan','Jasa','Retail','Pertanian','Teknologi','Lainnya']},{key:'description',label:'Deskripsi',type:'textarea',maxLength:5000},{key:'location_label',label:'Lokasi simulasi',type:'text',maxLength:300},{key:'contact_url',label:'URL kontak publik',type:'url'},{key:'cover_url',label:'URL gambar',type:'url'},{key:'consent_confirmed',label:'Persetujuan publikasi telah diperoleh',type:'checkbox',default:false}]
  },
  berita: {
    title:'Berita dan konten',description:'Kelola konten portal dengan alur draft, review, dan publikasi.',table:'cms_entries',permission:'cms.manage',writePermission:'cms.manage',scope:'village',orderBy:'updated_at',workflow:'cms',
    columns:[{key:'title',label:'Judul'},{key:'kind',label:'Jenis',format:'status'},{key:'status',label:'Status',format:'status'},{key:'updated_at',label:'Diperbarui',format:'date'}],
    fields:[{key:'kind',label:'Jenis konten',type:'select',required:true,options:['news','announcement','gallery','banner','profile','faq','document','navigation','event']},{key:'slug',label:'Slug',type:'text',required:true,maxLength:160},{key:'title',label:'Judul',type:'text',required:true,maxLength:200},{key:'summary',label:'Ringkasan',type:'textarea',maxLength:1000},{key:'body',label:'Isi konten',type:'textarea',maxLength:100000},{key:'cover_url',label:'URL gambar',type:'url'},{key:'seo_title',label:'Judul SEO',type:'text',maxLength:120},{key:'seo_description',label:'Deskripsi SEO',type:'textarea',maxLength:320}]
  },
  agenda: {
    title:'Agenda kegiatan',description:'Pengelolaan dan publikasi agenda simulasi.',table:'cms_entries',permission:'cms.manage',writePermission:'cms.manage',scope:'village',orderBy:'updated_at',workflow:'cms',filter:{key:'kind',value:'event'},
    columns:[{key:'title',label:'Judul agenda'},{key:'status',label:'Status',format:'status'},{key:'published_at',label:'Publikasi',format:'date'}],
    fields:[{key:'slug',label:'Slug',type:'text',required:true,maxLength:160},{key:'title',label:'Judul agenda',type:'text',required:true,maxLength:200},{key:'summary',label:'Ringkasan',type:'textarea',maxLength:1000},{key:'body',label:'Deskripsi agenda',type:'textarea',maxLength:100000},{key:'cover_url',label:'URL gambar',type:'url'}]
  },
  media: {
    title:'Media library',description:'Katalog referensi media publik melalui URL HTTPS.',table:'media_library',permission:'cms.manage',writePermission:'cms.manage',scope:'village',orderBy:'created_at',
    columns:[{key:'title',label:'Judul'},{key:'media_type',label:'Jenis'},{key:'credit',label:'Kredit'},{key:'active',label:'Aktif',format:'boolean'}],
    fields:[{key:'title',label:'Judul',type:'text',required:true,maxLength:200},{key:'source_url',label:'URL media',type:'url',required:true},{key:'media_type',label:'Jenis media',type:'select',required:true,options:['image','video','document','other']},{key:'alt_text',label:'Teks alternatif',type:'text',maxLength:500},{key:'credit',label:'Kredit sumber',type:'text',maxLength:300},{key:'active',label:'Aktif',type:'checkbox',default:true}]
  },
  roles: {
    title:'Role dan permission',description:'Daftar peran dan batas kewenangan sistem.',table:'roles',permission:'roles.manage',scope:'global',orderBy:'code',ascending:true,
    columns:[{key:'code',label:'Kode role'},{key:'name',label:'Nama role'},{key:'scope_type',label:'Cakupan'},{key:'description',label:'Deskripsi'}],note:'Penugasan role hanya dapat dilakukan melalui operasi administratif backend yang telah diotorisasi.'
  },
  audit: {
    title:'Audit trail',description:'Riwayat perubahan sistem. Log tidak dapat diedit atau dihapus melalui browser.',table:'audit_logs',permission:'audit.read',scope:'village',orderBy:'created_at',
    columns:[{key:'created_at',label:'Waktu',format:'date'},{key:'entity_type',label:'Entitas'},{key:'entity_id',label:'Referensi'},{key:'action',label:'Aktivitas',format:'status'},{key:'actor_id',label:'Aktor'}]
  },
  ai: {
    title:'PAM AI Knowledge Base',description:'Kelola referensi dan proses persetujuan sumber pengetahuan.',table:'ai_knowledge_base',permission:'ai.manage',writePermission:'ai.manage',scope:'global',orderBy:'updated_at',workflow:'ai',
    columns:[{key:'title',label:'Judul'},{key:'category',label:'Kategori'},{key:'status',label:'Status',format:'status'},{key:'updated_at',label:'Diperbarui',format:'date'}],
    fields:[{key:'title',label:'Judul referensi',type:'text',required:true,maxLength:200},{key:'category',label:'Kategori',type:'text',required:true,maxLength:120,default:'Informasi umum'},{key:'content',label:'Isi referensi',type:'textarea',required:true,maxLength:50000},{key:'source_url',label:'URL sumber',type:'url',required:true},{key:'source_date',label:'Tanggal sumber',type:'date'}],note:'Inferensi AI belum diaktifkan. Kredensial provider tidak boleh disimpan di frontend.'
  },
  settings: {
    title:'Pengaturan sistem',description:'Konfigurasi nonrahasia portal.',table:'system_settings',permission:'settings.manage',scope:'global',orderBy:'key',ascending:true,
    columns:[{key:'key',label:'Pengaturan'},{key:'value',label:'Nilai'},{key:'description',label:'Deskripsi'},{key:'updated_at',label:'Diperbarui',format:'date'}]
  }
}
