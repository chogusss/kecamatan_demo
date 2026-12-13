<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { FileText, MessageSquare, Bell, CheckCircle2, Clock, ArrowRight, Plus, Search, FolderOpen, UserRound, RefreshCw, AlertCircle, Inbox, ChevronLeft, ChevronRight, LoaderCircle } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'
import ServiceQueue from './ServiceQueue.vue'

type Row = Record<string, any>
const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const page = computed(() => String(route.name || 'citizen-home'))
const busy = ref(false), saving = ref(false)
const error = ref(''), success = ref(''), search = ref(''), filter = ref('all')
const pageIndex = ref(0), pageSize = 10
const requests = ref<Row[]>([]), complaints = ref<Row[]>([]), services = ref<Row[]>([]), villages = ref<Row[]>([])
const notifications = ref<Row[]>([]), documents = ref<Row[]>([]), history = ref<Row[]>([]), requirements = ref<Row[]>([])
const detail = ref<Row | null>(null), survey = ref<Row | null>(null)
const counts = ref({ requests: 0, pending: 0, completed: 0, complaints: 0, unread: 0 })
const selectedService = ref(''), villageId = ref(''), category = ref(''), title = ref(''), description = ref(''), location = ref(''), purpose = ref(''), fullName = ref('')
const announcementPreference = ref(true), confirmedDemo = ref(false), rating = ref(5), feedback = ref('')
let loadSequence = 0

const categories = ['Jalan Rusak','Sampah','Drainase dan Banjir','Penerangan Jalan','Keamanan Lingkungan','Fasilitas Umum','Pelayanan','Permasalahan Sosial','Lainnya']
const statusNames: Record<string,string> = { submitted:'Diajukan',in_review:'Dalam pemeriksaan',needs_revision:'Perlu revisi',verified:'Terverifikasi',approved:'Disetujui',rejected:'Ditolak',completed:'Selesai',cancelled:'Dibatalkan',in_progress:'Dalam penanganan',resolved:'Diselesaikan',closed:'Ditutup',needs_information:'Perlu informasi',referred:'Dirujuk',pending:'Menunggu pemeriksaan',clean:'Lolos pemeriksaan' }
const statusLabel = (status: string) => statusNames[status] || status
const formatDate = (value?: string) => value ? new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeStyle:'short',timeZone:'Asia/Jakarta'}).format(new Date(value)) : 'Belum tersedia'
const headings: Record<string,string> = { 'citizen-home':'Ringkasan warga','citizen-services':'Katalog pelayanan','citizen-new-service':'Ajukan pelayanan','citizen-service-detail':'Detail permohonan','citizen-history':'Riwayat permohonan','citizen-complaints':'Pengaduan masyarakat','citizen-new-complaint':'Buat pengaduan','citizen-complaint-detail':'Detail pengaduan','citizen-documents':'Dokumen saya','citizen-notifications':'Notifikasi','citizen-profile':'Profil saya','citizen-settings':'Pengaturan akun' }
const heading = computed(() => headings[page.value] || 'Ruang warga')
const chosenService = computed(() => services.value.find(s => s.id === selectedService.value))
const visibleServices = computed(() => services.value.filter(s => (!villageId.value || s.village_id === villageId.value) && `${s.name} ${s.category} ${s.description}`.toLowerCase().includes(search.value.toLowerCase())))
const currentRows = computed(() => page.value === 'citizen-complaints' ? complaints.value : requests.value)
const filteredRows = computed(() => currentRows.value.filter(r => (filter.value === 'all' || r.status === filter.value) && `${r.ticket_number} ${r.title || r.service_types?.name || ''} ${r.status}`.toLowerCase().includes(search.value.toLowerCase())))
const pagedRows = computed(() => filteredRows.value.slice(pageIndex.value*pageSize,(pageIndex.value+1)*pageSize))
const totalPages = computed(() => Math.max(1,Math.ceil(filteredRows.value.length/pageSize)))
const statuses = computed(() => [...new Set(currentRows.value.map(r => r.status as string))])
const overview = computed(() => [
  { label:'Total permohonan',value:counts.value.requests,icon:FileText,path:'/app/riwayat',tone:'blue' },
  { label:'Dalam proses',value:counts.value.pending,icon:Clock,path:'/app/riwayat',tone:'orange' },
  { label:'Pelayanan selesai',value:counts.value.completed,icon:CheckCircle2,path:'/app/riwayat',tone:'green' },
  { label:'Total pengaduan',value:counts.value.complaints,icon:MessageSquare,path:'/app/pengaduan',tone:'purple' }
])
function unwrap(result: {data:any;error:any}) { if(result.error)throw new Error('Data belum dapat diproses. Periksa koneksi dan hak akses Anda.');return result.data }
function countResult(result: {count:number|null;error:any}) { if(result.error)throw new Error('Statistik belum dapat dimuat.');return result.count??0 }
function resetForm(){title.value='';description.value='';location.value='';purpose.value='';category.value='';confirmedDemo.value=false;rating.value=5;feedback.value=''}

async function load(){
  const seq=++loadSequence
  busy.value=true;error.value='';success.value='';detail.value=null;history.value=[];survey.value=null;requirements.value=[];documents.value=[];requests.value=[];complaints.value=[];services.value=[];notifications.value=[]
  try{
    const db=requireBackend(), uid=auth.user?.id, target=page.value
    if(!uid||!auth.authorized)throw new Error('Akses akun belum tersedia.')
    const ownRequests=()=>db.from('service_requests').select('*,service_types(name,category),villages(name)').eq('applicant_id',uid)
    const ownComplaints=()=>db.from('complaints').select('*,villages(name)').eq('reporter_id',uid)
    if(target==='citizen-home'){
      const r=await Promise.all([
        ownRequests().order('created_at',{ascending:false}).limit(5),ownComplaints().order('created_at',{ascending:false}).limit(5),
        db.from('service_requests').select('id',{count:'exact',head:true}).eq('applicant_id',uid),
        db.from('service_requests').select('id',{count:'exact',head:true}).eq('applicant_id',uid).in('status',['submitted','in_review','needs_revision','verified','approved']),
        db.from('service_requests').select('id',{count:'exact',head:true}).eq('applicant_id',uid).eq('status','completed'),
        db.from('complaints').select('id',{count:'exact',head:true}).eq('reporter_id',uid),
        db.from('notifications').select('id',{count:'exact',head:true}).eq('user_id',uid).is('read_at',null)
      ])
      if(seq!==loadSequence)return
      requests.value=unwrap(r[0])||[];complaints.value=unwrap(r[1])||[]
      counts.value={requests:countResult(r[2]),pending:countResult(r[3]),completed:countResult(r[4]),complaints:countResult(r[5]),unread:countResult(r[6])}
    }else if(['citizen-services','citizen-new-service','citizen-new-complaint'].includes(target)){
      const r=await Promise.all([db.from('villages').select('id,name').eq('active',true).eq('is_demo',true).order('name'),db.from('service_types').select('*,villages(name)').eq('active',true).eq('is_demo',true).order('name')])
      if(seq!==loadSequence)return
      villages.value=unwrap(r[0])||[];services.value=unwrap(r[1])||[]
      if(target==='citizen-new-service')selectedService.value=services.value.some(s=>s.id===route.query.service)?String(route.query.service):''
    }else if(target==='citizen-history'){
      const r=await ownRequests().order('created_at',{ascending:false}).limit(100)
      if(seq===loadSequence)requests.value=unwrap(r)||[]
    }else if(target==='citizen-complaints'){
      const r=await ownComplaints().order('created_at',{ascending:false}).limit(100)
      if(seq===loadSequence)complaints.value=unwrap(r)||[]
    }else if(target==='citizen-service-detail'){
      const id=String(route.params.id), record=unwrap(await ownRequests().eq('id',id).single())
      const r=await Promise.all([db.from('service_status_history').select('id,previous_status,new_status,note,created_at').eq('request_id',id).order('created_at'),db.from('service_requirements').select('id,name,description,required').eq('service_type_id',record.service_type_id).order('sort_order'),db.from('service_documents').select('id,original_name,mime_type,size_bytes,scan_status,created_at').eq('request_id',id),db.from('satisfaction_surveys').select('rating,feedback').eq('request_id',id).maybeSingle()])
      if(seq!==loadSequence)return
      detail.value=record;purpose.value=record.purpose;history.value=unwrap(r[0])||[];requirements.value=unwrap(r[1])||[];documents.value=unwrap(r[2])||[];survey.value=unwrap(r[3])
    }else if(target==='citizen-complaint-detail'){
      const id=String(route.params.id), record=unwrap(await ownComplaints().eq('id',id).single())
      const r=await db.from('complaint_updates').select('id,event_type,previous_status,new_status,note,created_at').eq('complaint_id',id).order('created_at')
      if(seq!==loadSequence)return
      detail.value=record;history.value=unwrap(r)||[]
    }else if(target==='citizen-notifications'){
      const r=await db.from('notifications').select('id,title,message,action_path,read_at,created_at').eq('user_id',uid).order('created_at',{ascending:false}).limit(100)
      if(seq===loadSequence)notifications.value=unwrap(r)||[]
    }else if(target==='citizen-documents'){
      const r=await db.from('service_documents').select('id,original_name,mime_type,size_bytes,scan_status,created_at,request_id,service_requests!inner(applicant_id,ticket_number)').eq('service_requests.applicant_id',uid).order('created_at',{ascending:false}).limit(100)
      if(seq===loadSequence)documents.value=unwrap(r)||[]
    }else if(target==='citizen-profile'){fullName.value=auth.profile?.full_name||''}
    else if(target==='citizen-settings'){
      const r=await db.from('notification_preferences').select('announcements_enabled').eq('user_id',uid).maybeSingle()
      if(seq===loadSequence)announcementPreference.value=unwrap(r)?.announcements_enabled??true
    }
  }catch(e){if(seq===loadSequence)error.value=e instanceof Error?e.message:'Data tidak tersedia.'}
  finally{if(seq===loadSequence)busy.value=false}
}
async function mutate(action:()=>Promise<void>){
  if(saving.value)return
  saving.value=true;error.value='';success.value=''
  try{await action()}catch(e){error.value=e instanceof Error?e.message:'Permintaan gagal.'}finally{saving.value=false}
}
async function submitService(){await mutate(async()=>{
  if(!confirmedDemo.value)throw new Error('Konfirmasikan penggunaan data sintetis.')
  const r=unwrap(await requireBackend().rpc('submit_service_request',{p_service_type_id:selectedService.value,p_purpose:purpose.value}))
  await router.push(`/app/layanan/${r.id}`)
})}
async function submitComplaint(){await mutate(async()=>{
  if(!confirmedDemo.value)throw new Error('Konfirmasikan penggunaan data sintetis.')
  const r=unwrap(await requireBackend().rpc('submit_complaint',{p_village_id:villageId.value,p_category:category.value,p_title:title.value,p_description:description.value,p_location_description:location.value||null}))
  await router.push(`/app/pengaduan/${r.id}`)
})}
async function reviseRequest(){await mutate(async()=>{unwrap(await requireBackend().rpc('revise_service_request',{p_request_id:detail.value?.id,p_purpose:purpose.value}));await load();if(!error.value)success.value='Revisi berhasil dikirim.'})}
async function cancelRequest(){if(!window.confirm('Batalkan permohonan simulasi ini?'))return;await mutate(async()=>{unwrap(await requireBackend().rpc('transition_service_request',{p_request_id:detail.value?.id,p_next_status:'cancelled',p_note:''}));await load();if(!error.value)success.value='Permohonan dibatalkan.'})}
async function addInformation(){await mutate(async()=>{unwrap(await requireBackend().rpc('add_complaint_information',{p_complaint_id:detail.value?.id,p_information:description.value}));description.value='';await load();if(!error.value)success.value='Informasi tambahan berhasil dikirim.'})}
async function closeComplaint(){if(!window.confirm('Tutup pengaduan yang telah diselesaikan?'))return;await mutate(async()=>{unwrap(await requireBackend().rpc('transition_complaint',{p_complaint_id:detail.value?.id,p_next_status:'closed',p_note:''}));await load();if(!error.value)success.value='Pengaduan ditutup.'})}
async function submitSurvey(){await mutate(async()=>{unwrap(await requireBackend().rpc('submit_satisfaction_survey',{p_request_id:detail.value?.id,p_rating:rating.value,p_feedback:feedback.value}));await load();if(!error.value)success.value='Terima kasih. Penilaian telah tersimpan.'})}
async function markRead(id:string|null=null){await mutate(async()=>{unwrap(await requireBackend().rpc('mark_notifications_read',{p_notification_id:id}));await load()})}
async function updateProfile(){await mutate(async()=>{const uid=auth.user?.id;if(!uid)throw new Error('Sesi tidak tersedia.');unwrap(await requireBackend().from('profiles').update({full_name:fullName.value.trim()}).eq('id',uid).select('id').single());await auth.refreshAccess();if(auth.authorized)success.value='Profil berhasil diperbarui.'})}
async function updatePreferences(){await mutate(async()=>{unwrap(await requireBackend().rpc('save_notification_preferences',{p_announcements_enabled:announcementPreference.value}));success.value='Preferensi berhasil disimpan.'})}
watch(()=>route.fullPath,()=>{search.value='';filter.value='all';pageIndex.value=0;villageId.value='';selectedService.value='';resetForm();void load()},{immediate:true})
watch([search,filter],()=>{pageIndex.value=0})
</script>

<template>
  <section class="cd-page">
  <header class="cd-heading">
    <div><span class="cd-eyebrow">RUANG WARGA</span><h1>{{ page==='citizen-home' ? 'Halo, '+auth.displayName+'.' : heading }}</h1><p>{{page==='citizen-home'?'Kelola pelayanan dan pengaduan dalam satu tempat.':'Pamulang Digital | Layanan demonstrasi'}}</p></div>
    <button class="cd-button secondary" :disabled="busy||saving" @click="load"><RefreshCw :size="16"/> Muat ulang</button>
  </header>
  <div v-if="error" class="cd-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div>
  <div v-if="success" class="cd-alert success" role="status"><CheckCircle2 :size="18"/>{{success}}</div>
  <div v-if="busy" class="cd-empty" role="status"><LoaderCircle class="cd-spin" :size="28"/>Memuat data dari backend...</div>
  <template v-else>
    <template v-if="page==='citizen-home'&&!error">
      <div class="cd-metrics"><RouterLink v-for="item in overview" :key="item.label" :to="item.path" class="cd-card cd-metric"><span class="cd-metric-icon" :class="item.tone"><component :is="item.icon" :size="21"/></span><span class="cd-metric-value">{{item.value.toLocaleString('id-ID')}}</span><span>{{item.label}}</span></RouterLink></div>
      <div class="cd-quick"><div><span class="cd-eyebrow">PELAYANAN DIGITAL</span><h2>Apa yang ingin Anda lakukan?</h2><p>Ajukan permohonan atau sampaikan pengaduan simulasi.</p></div><div class="cd-actions"><RouterLink to="/app/layanan/baru" class="cd-button primary"><Plus :size="17"/> Ajukan layanan</RouterLink><RouterLink to="/app/pengaduan/baru" class="cd-button secondary"><MessageSquare :size="17"/> Buat pengaduan</RouterLink></div></div>
      <div class="cd-two">
        <article class="cd-card"><div class="cd-card-heading"><h2>Permohonan terbaru</h2><RouterLink to="/app/riwayat">Lihat semua <ArrowRight :size="15"/></RouterLink></div><div v-if="!requests.length" class="cd-empty compact"><Inbox :size="26"/>Belum ada permohonan.</div><RouterLink v-for="r in requests" :key="r.id" :to="`/app/layanan/${r.id}`" class="cd-record"><div><strong>{{r.service_types?.name||'Permohonan layanan'}}</strong><small>{{formatDate(r.created_at)}}</small></div><span class="cd-status" :data-status="r.status">{{statusLabel(r.status)}}</span></RouterLink></article>
        <article class="cd-card"><div class="cd-card-heading"><h2>Pengaduan terbaru</h2><RouterLink to="/app/pengaduan">Lihat semua <ArrowRight :size="15"/></RouterLink></div><div v-if="!complaints.length" class="cd-empty compact"><Inbox :size="26"/>Belum ada pengaduan.</div><RouterLink v-for="c in complaints" :key="c.id" :to="`/app/pengaduan/${c.id}`" class="cd-record"><div><strong>{{c.title}}</strong><small>{{formatDate(c.created_at)}}</small></div><span class="cd-status" :data-status="c.status">{{statusLabel(c.status)}}</span></RouterLink></article>
      </div>
      <RouterLink to="/app/notifikasi" class="cd-card cd-record"><div><strong>Notifikasi</strong><small>{{counts.unread}} pesan belum dibaca</small></div><Bell :size="22"/></RouterLink>
    </template>
    <template v-else-if="page==='citizen-services'">
      <div class="cd-toolbar"><label class="cd-search"><Search :size="18"/><input v-model="search" aria-label="Cari layanan" placeholder="Cari layanan..."/></label><select v-model="villageId" aria-label="Filter wilayah"><option value="">Semua wilayah</option><option v-for="v in villages" :key="v.id" :value="v.id">{{v.name}}</option></select></div>
      <div class="cd-service-grid"><article v-for="s in visibleServices" :key="s.id" class="cd-card cd-service"><span class="cd-metric-icon green"><FileText :size="22"/></span><small>{{s.category}} | {{s.villages?.name}}</small><h2>{{s.name}}</h2><p>{{s.description}}</p><small>Estimasi simulasi: {{s.sla_days?s.sla_days+' hari':'Belum ditentukan'}}</small><RouterLink :to="{path:'/app/layanan/baru',query:{service:s.id}}" class="cd-button primary">Ajukan layanan <ArrowRight :size="16"/></RouterLink></article></div>
      <div v-if="!visibleServices.length&&!error" class="cd-empty"><Inbox :size="28"/>Layanan tidak ditemukan.</div>
    </template>
    <form v-else-if="page==='citizen-new-service'" class="cd-card cd-form" @submit.prevent="submitService">
      <h2>Informasi permohonan</h2><label>Jenis pelayanan<select v-model="selectedService" required><option disabled value="">Pilih pelayanan</option><option v-for="s in services" :key="s.id" :value="s.id">{{s.name}} | {{s.villages?.name}}</option></select></label><p v-if="chosenService" class="cd-help">{{chosenService.procedure_text}}</p><label>Tujuan permohonan<textarea v-model="purpose" required minlength="10" maxlength="2000" rows="5" placeholder="Jelaskan keperluan menggunakan informasi fiktif."></textarea></label><label class="cd-check"><input v-model="confirmedDemo" type="checkbox" required/>Saya hanya menggunakan data sintetis.</label><div class="cd-actions"><RouterLink to="/app/layanan" class="cd-button secondary">Kembali</RouterLink><button class="cd-button primary" :disabled="saving||!services.length">{{saving?'Mengirim...':'Kirim permohonan'}}</button></div>
    </form>
    <form v-else-if="page==='citizen-new-complaint'" class="cd-card cd-form" @submit.prevent="submitComplaint">
      <h2>Informasi pengaduan</h2><label>Wilayah simulasi<select v-model="villageId" required><option disabled value="">Pilih wilayah</option><option v-for="v in villages" :key="v.id" :value="v.id">{{v.name}}</option></select></label><label>Kategori<select v-model="category" required><option disabled value="">Pilih kategori</option><option v-for="c in categories" :key="c">{{c}}</option></select></label><label>Judul<input v-model="title" minlength="5" maxlength="160" required placeholder="Contoh pengaduan simulasi"/></label><label>Deskripsi<textarea v-model="description" minlength="20" maxlength="5000" rows="5" required></textarea></label><label>Lokasi simulasi (opsional)<input v-model="location" maxlength="500" placeholder="Contoh: Blok Simulasi A"/></label><label class="cd-check"><input v-model="confirmedDemo" type="checkbox" required/>Saya memahami pengaduan ini tidak dikirim ke instansi pemerintah.</label><div class="cd-actions"><RouterLink to="/app/pengaduan" class="cd-button secondary">Kembali</RouterLink><button class="cd-button primary" :disabled="saving||!villages.length">{{saving?'Mengirim...':'Kirim pengaduan'}}</button></div>
    </form>
    <template v-else-if="['citizen-history','citizen-complaints'].includes(page)">
      <div class="cd-toolbar"><label class="cd-search"><Search :size="18"/><input v-model="search" aria-label="Cari tiket" placeholder="Cari nomor tiket atau judul..."/></label><select v-model="filter" aria-label="Filter status"><option value="all">Semua status</option><option v-for="s in statuses" :key="s" :value="s">{{statusLabel(s)}}</option></select><RouterLink :to="page==='citizen-complaints'?'/app/pengaduan/baru':'/app/layanan/baru'" class="cd-button primary"><Plus :size="17"/> Buat baru</RouterLink></div>
      <article class="cd-card"><div v-if="!pagedRows.length&&!error" class="cd-empty"><Inbox :size="30"/>Tidak ada data yang cocok.</div><RouterLink v-for="r in pagedRows" :key="r.id" :to="`${page==='citizen-complaints'?'/app/pengaduan':'/app/layanan'}/${r.id}`" class="cd-record"><div><strong>{{r.title||r.service_types?.name||'Permohonan layanan'}}</strong><small class="cd-ticket">{{r.ticket_number}}</small><small>{{formatDate(r.created_at)}}</small></div><span class="cd-status" :data-status="r.status">{{statusLabel(r.status)}}</span><ChevronRight :size="17"/></RouterLink><div class="cd-pagination"><span>{{filteredRows.length}} hasil | Maksimum 100 data terbaru</span><button class="cd-button secondary" aria-label="Halaman sebelumnya" :disabled="pageIndex===0" @click="pageIndex--"><ChevronLeft :size="16"/></button><span>{{pageIndex+1}} / {{totalPages}}</span><button class="cd-button secondary" aria-label="Halaman berikutnya" :disabled="pageIndex+1>=totalPages" @click="pageIndex++"><ChevronRight :size="16"/></button></div></article>
    </template>
    <template v-else-if="['citizen-service-detail','citizen-complaint-detail'].includes(page)&&detail">
      <div class="cd-two">
        <article class="cd-card"><span class="cd-status" :data-status="detail.status">{{statusLabel(detail.status)}}</span><h2 class="cd-detail-title">{{detail.title||detail.service_types?.name||'Permohonan layanan'}}</h2><p class="cd-ticket">{{detail.ticket_number}}</p><dl class="cd-details"><dt>Wilayah</dt><dd>{{detail.villages?.name||'Simulasi'}}</dd><dt>Tanggal pengajuan</dt><dd>{{formatDate(detail.created_at)}}</dd><dt>Deskripsi</dt><dd>{{detail.purpose||detail.description}}</dd><dt v-if="detail.resolution_note">Hasil penanganan</dt><dd v-if="detail.resolution_note">{{detail.resolution_note}}</dd><dt v-if="detail.revision_note">Catatan revisi</dt><dd v-if="detail.revision_note">{{detail.revision_note}}</dd></dl>
          <form v-if="detail.status==='needs_revision'" class="cd-form" @submit.prevent="reviseRequest"><label>Perbaiki tujuan permohonan<textarea v-model="purpose" minlength="10" maxlength="2000" required rows="4"></textarea></label><button class="cd-button primary" :disabled="saving">Kirim revisi</button></form>
          <form v-if="detail.status==='needs_information'" class="cd-form" @submit.prevent="addInformation"><label>Informasi tambahan<textarea v-model="description" minlength="10" maxlength="3000" required rows="4"></textarea></label><button class="cd-button primary" :disabled="saving">Kirim informasi</button></form>
          <button v-if="page==='citizen-service-detail'&&detail.status==='submitted'" class="cd-button secondary" :disabled="saving" @click="cancelRequest">Batalkan permohonan</button><button v-if="page==='citizen-complaint-detail'&&detail.status==='resolved'" class="cd-button primary" :disabled="saving" @click="closeComplaint">Konfirmasi selesai</button>
        </article>
        <article class="cd-card"><h2>Riwayat aktivitas</h2><ol class="cd-timeline"><li v-for="h in history" :key="h.id"><strong>{{h.new_status?statusLabel(h.new_status):'Aktivitas diperbarui'}}</strong><small>{{formatDate(h.created_at)}}</small><p v-if="h.note">{{h.note}}</p></li></ol><p v-if="!history.length" class="cd-help">Belum ada riwayat.</p></article>
      </div>
      <article v-if="page==='citizen-service-detail'" class="cd-card"><ServiceQueue :key="detail.id" :request-id="detail.id" :village-id="detail.village_id" :request-status="detail.status" :readonly="true"/></article>
      <article v-if="page==='citizen-service-detail'" class="cd-card"><h2>Persyaratan dan dokumen</h2><div v-for="r in requirements" :key="r.id" class="cd-record"><div><strong>{{r.name}}</strong><small>{{r.description}}</small></div><span>{{r.required?'Wajib':'Opsional'}}</span></div><div v-for="d in documents" :key="d.id" class="cd-record"><div><strong>{{d.original_name}}</strong><small>{{formatDate(d.created_at)}}</small></div><span>{{statusLabel(d.scan_status)}}</span></div><p class="cd-help">Upload dan unduh belum diaktifkan sampai pemeriksaan keamanan dokumen tersedia.</p></article>
      <form v-if="page==='citizen-service-detail'&&detail.status==='completed'&&!survey" class="cd-card cd-form" @submit.prevent="submitSurvey"><h2>Survei kepuasan pelayanan</h2><label>Penilaian<select v-model.number="rating"><option v-for="n in 5" :key="n" :value="n">{{n}} / 5</option></select></label><label>Masukan<textarea v-model="feedback" maxlength="1000" rows="3"></textarea></label><button class="cd-button primary" :disabled="saving">Kirim penilaian</button></form>
      <article v-if="survey" class="cd-card"><h2>Penilaian Anda: {{survey.rating}} / 5</h2><p>{{survey.feedback}}</p></article>
    </template>
    <article v-else-if="page==='citizen-notifications'" class="cd-card"><div class="cd-card-heading"><h2>Pesan terbaru</h2><button class="cd-button secondary" :disabled="saving||!notifications.some(n=>!n.read_at)" @click="markRead()">Tandai semua dibaca</button></div><div v-if="!notifications.length&&!error" class="cd-empty"><Bell :size="30"/>Belum ada notifikasi.</div><div v-for="n in notifications" :key="n.id" class="cd-record"><div><strong>{{!n.read_at?'[Baru] ':''}}{{n.title}}</strong><p>{{n.message}}</p><small>{{formatDate(n.created_at)}}</small><RouterLink v-if="n.action_path?.startsWith('/app/')" :to="n.action_path">Lihat rincian</RouterLink></div><button v-if="!n.read_at" class="cd-button secondary" :disabled="saving" @click="markRead(n.id)">Tandai dibaca</button></div></article>
    <article v-else-if="page==='citizen-documents'" class="cd-card"><h2>Arsip dokumen pelayanan</h2><div v-if="!documents.length&&!error" class="cd-empty"><FolderOpen :size="30"/>Belum ada dokumen terdaftar.</div><RouterLink v-for="d in documents" :key="d.id" :to="`/app/layanan/${d.request_id}`" class="cd-record"><div><strong>{{d.original_name}}</strong><small>{{Math.ceil(d.size_bytes/1024)}} KB | {{formatDate(d.created_at)}}</small></div><span>{{statusLabel(d.scan_status)}}</span></RouterLink><p class="cd-help">Penerbitan surat resmi dan unduh file belum tersedia pada lingkungan demonstrasi.</p></article>
    <form v-else-if="page==='citizen-profile'" class="cd-card cd-form" @submit.prevent="updateProfile"><div class="cd-card-heading"><h2>Informasi akun</h2><UserRound :size="22"/></div><label>Nama simulasi<input v-model="fullName" minlength="2" maxlength="120" required/></label><label>Email akun<input :value="auth.user?.email||''" readonly/></label><label>Role<input :value="auth.roleLabels.join(', ')" readonly/></label><p class="cd-help">Status verifikasi identitas: {{auth.profile?.verified_at?'Terverifikasi':'Belum diverifikasi'}}</p><button class="cd-button primary" :disabled="saving">Simpan profil</button></form>
    <form v-else-if="page==='citizen-settings'" class="cd-card cd-form" @submit.prevent="updatePreferences"><h2>Preferensi notifikasi</h2><label class="cd-check"><input v-model="announcementPreference" type="checkbox"/>Izinkan notifikasi pengumuman</label><p class="cd-help">Notifikasi status pelayanan dan pengaduan tetap dikirim. Email, WhatsApp, dan web push belum terhubung.</p><button class="cd-button primary" :disabled="saving">Simpan preferensi</button><h2>Keamanan akun</h2><p class="cd-help">Kata sandi dapat diperbarui melalui pemulihan akun setelah keluar dari sesi ini.</p><RouterLink to="/mfa" class="cd-button secondary">Kelola autentikasi dua faktor</RouterLink></form>
  </template>
</section>
</template>

<style scoped>
.cd-page{display:grid;gap:22px;min-width:0}.cd-heading,.cd-card-heading,.cd-toolbar,.cd-actions,.cd-pagination{display:flex;align-items:center;gap:12px;flex-wrap:wrap}.cd-heading,.cd-card-heading{justify-content:space-between}.cd-eyebrow{font-size:10px;letter-spacing:.12em;color:var(--primary,#047857);font-weight:700}.cd-heading h1{font-size:clamp(25px,3vw,38px);letter-spacing:-.045em;line-height:1.15;margin:7px 0}.cd-heading p,.cd-help,.cd-card p{color:var(--muted,#68686d);font-size:13px;line-height:1.7;margin:6px 0;overflow-wrap:anywhere}.cd-card{min-width:0;padding:22px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:17px;color:inherit}.cd-card h2,.cd-quick h2{font-size:18px;letter-spacing:-.025em;margin:0;line-height:1.35}.cd-metrics,.cd-service-grid,.cd-two{display:grid;gap:16px;min-width:0}.cd-metrics{grid-template-columns:repeat(4,minmax(0,1fr))}.cd-service-grid{grid-template-columns:repeat(auto-fit,minmax(min(240px,100%),1fr))}.cd-two{grid-template-columns:repeat(2,minmax(0,1fr))}.cd-metric{display:grid;gap:10px;text-decoration:none;font-size:12px;color:var(--muted,#68686d);transition:border-color .15s,box-shadow .15s}.cd-metric:hover{border-color:#10b981;box-shadow:0 5px 20px #0478570d}.cd-metric-value{font-size:32px;font-weight:700;color:var(--text,#1d1d1f);letter-spacing:-.04em;font-variant-numeric:tabular-nums}.cd-metric-icon{display:grid;place-items:center;width:43px;height:43px;border-radius:12px}.cd-metric-icon.green{background:#d1fae5;color:#047857}.cd-metric-icon.blue{background:#dbeafe;color:#1d4ed8}.cd-metric-icon.orange{background:#fef3c7;color:#92400e}.cd-metric-icon.purple{background:#ede9fe;color:#6d28d9}.cd-quick{display:flex;align-items:center;justify-content:space-between;gap:16px;flex-wrap:wrap;padding:25px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:18px}.cd-quick h2{margin-top:7px}.cd-quick p{color:var(--muted,#68686d);font-size:13px;margin:7px 0}.cd-button{min-height:44px;display:inline-flex;justify-content:center;align-items:center;gap:8px;padding:10px 15px;border-radius:11px;font:inherit;font-size:12px;font-weight:600;border:1px solid transparent;text-decoration:none;cursor:pointer;line-height:1.4;box-sizing:border-box}.cd-button.primary{background:#047857;color:white}.cd-button.secondary{background:var(--surface,#fff);color:var(--text,#1d1d1f);border-color:var(--border,#e5e5ea)}.cd-button:hover{filter:brightness(.96)}.cd-button:disabled{opacity:.5;cursor:not-allowed}.cd-button svg,.cd-record>svg{flex-shrink:0}.cd-card-heading a,.cd-record a{display:inline-flex;align-items:center;gap:5px;color:var(--primary,#047857);font-size:12px;font-weight:600;text-decoration:none}.cd-record{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:17px 0;border-bottom:1px solid var(--border,#e5e5ea);color:inherit;text-decoration:none;min-width:0}.cd-record:last-child{border-bottom:0}a.cd-record:hover strong{color:var(--primary,#047857)}.cd-record>div{flex:1;min-width:0;display:grid;gap:4px}.cd-record strong{font-size:13px;overflow-wrap:anywhere}.cd-record small,.cd-service small,.cd-pagination,.cd-timeline small{font-size:11px;color:var(--muted,#68686d);overflow-wrap:anywhere}.cd-ticket{overflow-wrap:anywhere;font-size:11px;font-family:monospace}.cd-status{display:inline-block;max-width:145px;font-size:11px;line-height:1.4;padding:5px 9px;border-radius:8px;background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f);flex-shrink:0;overflow-wrap:anywhere}.cd-status[data-status=completed],.cd-status[data-status=resolved],.cd-status[data-status=approved],.cd-status[data-status=clean]{background:#d1fae5;color:#065f46}.cd-status[data-status=needs_revision],.cd-status[data-status=needs_information],.cd-status[data-status=pending]{background:#fef3c7;color:#92400e}.cd-status[data-status=rejected],.cd-status[data-status=cancelled]{background:#fee2e2;color:#991b1b}.cd-status[data-status=in_review],.cd-status[data-status=in_progress],.cd-status[data-status=verified]{background:#dbeafe;color:#1e40af}.cd-empty{display:grid;justify-items:center;gap:12px;padding:48px 18px;text-align:center;color:var(--muted,#68686d);font-size:13px}.cd-empty.compact{padding:30px 12px}.cd-alert{display:flex;align-items:flex-start;gap:10px;padding:14px;border-radius:12px;font-size:13px;line-height:1.6;overflow-wrap:anywhere}.cd-alert svg{flex-shrink:0;margin-top:2px}.cd-alert.danger{background:#fee2e2;color:#991b1b}.cd-alert.success{background:#d1fae5;color:#065f46}.cd-toolbar{align-items:stretch}.cd-search{display:flex;align-items:center;gap:10px;flex:1;min-width:min(180px,100%);background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:11px;padding:0 12px}.cd-search svg{flex-shrink:0;color:var(--muted,#68686d)}.cd-search input{min-width:0;width:100%;border:0;background:transparent;color:inherit;padding:12px 0;outline:none;font:inherit;font-size:13px}.cd-toolbar select,.cd-form input:not([type=checkbox]),.cd-form select,.cd-form textarea{width:100%;min-width:0;border:1px solid var(--border,#e5e5ea);border-radius:10px;padding:12px;background:var(--bg,#f5f5f7);color:inherit;font:inherit;font-size:14px;box-sizing:border-box}.cd-toolbar select{width:auto;max-width:100%}.cd-service{display:flex;flex-direction:column;align-items:flex-start;gap:10px}.cd-service p{flex:1}.cd-service .cd-button{width:100%;margin-top:6px}.cd-form{display:grid;gap:18px;max-width:760px}.cd-form label{display:grid;gap:8px;font-size:13px;font-weight:600;min-width:0}.cd-form textarea{resize:vertical;min-height:100px}.cd-form input[readonly]{opacity:.75;cursor:default}.cd-form .cd-check{display:flex;align-items:flex-start;gap:9px;font-weight:400;line-height:1.6}.cd-check input{accent-color:#047857;width:18px;height:18px;flex-shrink:0;margin-top:3px}.cd-form .cd-button{justify-self:start}.cd-pagination{justify-content:flex-end;padding-top:18px}.cd-pagination>span:first-child{margin-right:auto}.cd-detail-title{margin-top:15px!important;overflow-wrap:anywhere}.cd-details{display:grid;gap:7px;margin:22px 0}.cd-details dt{font-size:11px;font-weight:600;color:var(--muted,#68686d)}.cd-details dd{font-size:14px;margin:0 0 10px;line-height:1.65;white-space:pre-wrap;overflow-wrap:anywhere}.cd-timeline{padding:5px 0 0 18px;list-style:none;margin-top:24px}.cd-timeline li{position:relative;display:grid;gap:6px;border-left:1px solid var(--border,#e5e5ea);padding:0 0 22px 20px;font-size:13px}.cd-timeline li:before{content:'';position:absolute;left:-5px;top:3px;width:9px;height:9px;border-radius:50%;background:#047857}.cd-timeline li:last-child{padding-bottom:5px}.cd-spin{animation:cd-rotate 1s linear infinite}@keyframes cd-rotate{to{transform:rotate(360deg)}}.cd-page :is(button,a,input,select,textarea):focus-visible,.cd-search:focus-within{outline:2px solid #059669;outline-offset:3px}.cd-search input:focus-visible{outline:none}@media(max-width:1200px){.cd-metrics{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:700px){.cd-two{grid-template-columns:1fr}.cd-card{padding:16px}.cd-page{gap:16px}.cd-record{gap:8px;flex-wrap:wrap}.cd-status{max-width:105px}.cd-metric-value{font-size:27px}.cd-quick{padding:20px}.cd-toolbar select{flex:1}.cd-card-heading{align-items:flex-start}.cd-heading>.cd-button{min-height:40px}.cd-pagination>span:first-child{width:100%;margin-right:0}.cd-form .cd-actions{align-items:stretch}.cd-form .cd-actions>.cd-button{flex:1}}@media(max-width:360px){.cd-metrics{gap:10px}.cd-metric{padding:13px}.cd-metric-value{font-size:24px}.cd-quick .cd-actions{width:100%}.cd-quick .cd-button{width:100%}.cd-toolbar>*{max-width:100%}}@media(prefers-reduced-motion:reduce){.cd-spin{animation:none}.cd-metric{transition:none}}
</style>
