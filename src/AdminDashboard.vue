<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { Plus, Search, RefreshCw, AlertCircle, CheckCircle2, LoaderCircle, Inbox, Pencil, ChevronLeft, ChevronRight, X, ShieldCheck, ClipboardList, Eye, Save } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'
import { adminModules, type AdminField, type AdminColumn } from './adminModules'
import ServiceRequirements from './ServiceRequirements.vue'
import ServiceQueue from './ServiceQueue.vue'
import BudgetRealizations from './BudgetRealizations.vue'
import ComplaintAssignment from './ComplaintAssignment.vue'
import BusinessProducts from './BusinessProducts.vue'
import CmsRevisionHistory from './CmsRevisionHistory.vue'

type Row = Record<string, any>
type Action = { value: string; label: string; permission: string }
const auth = useAuthStore()
const route = useRoute()
const isExecutiveApproval = computed(() => route.name === 'executive-approvals')
const moduleKey = computed(() => isExecutiveApproval.value ? 'layanan' : String(route.name || '').replace(/^admin-/,''))
const config = computed(() => isExecutiveApproval.value ? { ...adminModules.layanan, title: 'Persetujuan permohonan', description: 'Tinjau permohonan terverifikasi dan catat keputusan lurah sesuai kewenangan wilayah.' } : adminModules[moduleKey.value])
const rows = ref<Row[]>([]), villages = ref<Row[]>([]), neighborhoods = ref<Row[]>([]), households = ref<Row[]>([]), serviceTypes = ref<Row[]>([])
const scopeId = ref(''), search = ref(''), statusFilter = ref('all')
const queueDate = ref('')
const busy = ref(false), saving = ref(false), error = ref(''), success = ref('')
const pageIndex = ref(0), pageSize = 15, rowLimit = 300
const selected = ref<Row|null>(null), editRecord = ref<Row|null>(null), editorOpen = ref(false)
const form = ref<Row>({}), extra = ref<Row>({})
const action = ref(''), note = ref(''), scheduleDate = ref(''), progress = ref(0), eventDate = ref(''), publish = ref(false)
const demoConfirmed = ref(false)
let sequence = 0

const labels: Record<string,string> = { submitted:'Diajukan',in_review:'Dalam review',needs_revision:'Perlu revisi',verified:'Terverifikasi',approved:'Disetujui',rejected:'Ditolak',completed:'Selesai',cancelled:'Dibatalkan',in_progress:'Dalam proses',resolved:'Diselesaikan',closed:'Ditutup',needs_information:'Perlu informasi',referred:'Dirujuk',draft:'Draft',scheduled:'Terjadwal',published:'Terbit',archived:'Diarsipkan',planned:'Direncanakan',delayed:'Tertunda',active:'Aktif',moved:'Pindah',deceased:'Meninggal',male:'Laki-laki',female:'Perempuan',unspecified:'Tidak ditentukan',head:'Kepala keluarga',spouse:'Pasangan',child:'Anak',parent:'Orang tua',other:'Lainnya',low:'Rendah',normal:'Normal',high:'Tinggi',urgent:'Mendesak',waiting:'Menunggu',called:'Dipanggil',served:'Dilayani',news:'Berita',announcement:'Pengumuman',event:'Agenda',gallery:'Galeri',banner:'Banner',profile:'Profil',faq:'FAQ',document:'Dokumen',navigation:'Navigasi',rt:'RT',rw:'RW',birth:'Kelahiran',death:'Kematian',move_in:'Pindah masuk',move_out:'Pindah keluar',correction:'Koreksi',single:'Belum menikah',married:'Menikah',divorced:'Cerai',widowed:'Cerai mati' }
const label = (value: unknown) => labels[String(value)] || String(value ?? '')
const today = () => new Intl.DateTimeFormat('en-CA',{year:'numeric',month:'2-digit',day:'2-digit',timeZone:'Asia/Jakarta'}).format(new Date())
function unwrap(result: {data:any;error:any}) { if(result.error) throw new Error('Operasi belum berhasil. Periksa hak akses, kelengkapan data, dan koneksi backend.'); return result.data }
function canFor(permission: string, village: string|null = scopeId.value || null) {
  return auth.authorized && auth.effectiveAssignments.some(a => a.permissions.includes(permission) && (a.role==='super_admin' || (village!==null && a.village_id===village && a.neighborhood_id===null)))
}
const readPermissions = computed(() => config.value ? [...new Set([config.value.permission,config.value.writePermission,...(config.value.workflow==='cms'?['cms.publish']:[]),...(config.value.workflow==='service'?['services.verify','services.approve']:[])].filter((p):p is string=>Boolean(p)))] : [])
const hasGlobalScope = computed(() => auth.effectiveAssignments.some(a=>a.role==='super_admin' && readPermissions.value.some(p=>a.permissions.includes(p))))
const allowedVillageIds = computed(() => [...new Set(auth.effectiveAssignments.filter(a=>a.village_id && !a.neighborhood_id && readPermissions.value.some(p=>a.permissions.includes(p))).map(a=>a.village_id as string))])
const allowedVillages = computed(() => villages.value.filter(v=>hasGlobalScope.value || allowedVillageIds.value.includes(v.id)))
const canRead = computed(() => Boolean(config.value && (config.value.scope==='global' ? readPermissions.value.some(p=>canFor(p,null)) : hasGlobalScope.value || (scopeId.value && readPermissions.value.some(p=>canFor(p))))))
const canWrite = computed(() => Boolean(config.value?.writePermission && canFor(config.value.writePermission,config.value.scope==='global'?null:scopeId.value)))
const statusKey = computed(() => config.value?.columns.some(c=>c.key==='status')?'status':config.value?.columns.some(c=>c.key==='moderation_status')?'moderation_status':'')
const statusOptions = computed(() => statusKey.value ? [...new Set(rows.value.map(r=>String(r[statusKey.value]||'')).filter(Boolean))] : [])
const filteredRows = computed(() => rows.value.filter(r => (statusFilter.value==='all'||r[statusKey.value]===statusFilter.value) && (config.value?.columns||[]).some(c=>String(r[c.key]??'').toLowerCase().includes(search.value.trim().toLowerCase()) || label(r[c.key]).toLowerCase().includes(search.value.trim().toLowerCase()))))
const totalPages = computed(() => Math.max(1,Math.ceil(filteredRows.value.length/pageSize)))
const pagedRows = computed(() => filteredRows.value.slice(pageIndex.value*pageSize,(pageIndex.value+1)*pageSize))
const activeRt = computed(() => neighborhoods.value.filter(n=>n.kind==='rt' && n.active))
const availableHouseholds = computed(() => households.value.filter(h=>h.neighborhood_id===extra.value.neighborhood_id && h.active))
const availableActions = computed<Action[]>(()=>{
  const r=selected.value, m=config.value
  if(!r||!m)return []
  let options: Action[]=[]
  const add=(values:string[],permission:string)=>values.forEach(value=>options.push({value,label:label(value),permission}))
  if(m.workflow==='service'){
    if(r.status==='submitted')add(['in_review'],'services.verify')
    if(r.status==='in_review')add(['needs_revision','verified'],'services.verify')
    if(r.status==='verified')add(['approved','rejected','needs_revision'],'services.approve')
    if(r.status==='approved'&&!isExecutiveApproval.value)add(['completed'],'services.verify')
    if(isExecutiveApproval.value)options=options.filter(a=>a.permission==='services.approve')
  }else if(m.workflow==='complaint'){
    const transitions:Record<string,string[]>={submitted:['verified','needs_information','rejected','referred'],verified:['in_progress','needs_information','referred'],in_progress:['resolved','needs_information','referred'],resolved:['closed','in_progress']}
    add(transitions[r.status]||[],'complaints.manage')
  }else if(m.workflow==='cms'){
    if(r.status==='draft')add(['in_review'],'cms.manage')
    if(r.status==='in_review'){add(['draft'],'cms.manage');add(['draft','scheduled','published'],'cms.publish')}
    if(r.status==='scheduled'){add(['draft'],'cms.publish');if(r.publish_at&&Date.parse(r.publish_at)<=Date.now())add(['published'],'cms.publish')}
    if(r.status==='published')add(['archived'],'cms.publish')
    if(r.status==='archived')add(['draft'],'cms.publish')
  }else if(m.workflow==='project'&&!['completed','cancelled'].includes(r.status))add(['in_progress','delayed','completed','cancelled'],'projects.manage')
  else if(m.workflow==='business'){
    const transitions:Record<string,string[]>={draft:['in_review'],in_review:['approved','rejected','draft'],approved:['approved','archived','draft'],rejected:['draft'],archived:['draft']}
    add(transitions[r.moderation_status]||[],'businesses.manage')
  }else if(m.workflow==='population'){
    if(r.status==='active')add(['death','move_out','birth'],'population.manage')
    if(r.status==='moved')add(['move_in'],'population.manage')
    add(['correction'],'population.manage')
  }else if(m.workflow==='ai'){
    const transitions:Record<string,string[]>={draft:['in_review'],in_review:['approved','draft'],approved:['archived'],archived:['draft']}
    add(transitions[r.status]||[],'ai.manage')
  }
  return options.filter(a=>canFor(a.permission,r.village_id||null)).filter((a,i,all)=>all.findIndex(b=>b.value===a.value)===i)
})

function displayCell(row:Row,column:AdminColumn):string {
  const v=row[column.key]
  if(v===null||v===undefined||v==='')return 'Tidak tersedia'
  if(column.format==='currency')return new Intl.NumberFormat('id-ID',{style:'currency',currency:'IDR',maximumFractionDigits:0}).format(Number(v))
  if(column.format==='number')return Number(v).toLocaleString('id-ID')
  if(column.format==='percent')return `${v}%`
  if(column.format==='boolean')return v?'Ya':'Tidak'
  if(column.format==='status')return label(v)
  if(column.format==='date'){const d=new Date(String(v));return Number.isNaN(d.getTime())?String(v):new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeZone:'Asia/Jakarta'}).format(d)}
  return typeof v==='object'?JSON.stringify(v):String(v)
}
function closeEditor(){editorOpen.value=false;editRecord.value=null;form.value={};extra.value={};demoConfirmed.value=false}
function closeDetail(){selected.value=null;action.value='';note.value='';scheduleDate.value='';publish.value=false;demoConfirmed.value=false}

async function load(){
  const seq=++sequence,m=config.value
  rows.value=[];neighborhoods.value=[];households.value=[];serviceTypes.value=[];error.value='';success.value='';busy.value=true;closeDetail();closeEditor()
  try{
    if(!m)return
    const db=requireBackend()
    const villageResult=await db.from('villages').select('id,name').eq('active',true).eq('is_demo',true).order('name')
    if(seq!==sequence)return
    villages.value=unwrap(villageResult)||[]
    if(m.scope==='village'&&!hasGlobalScope.value&&!allowedVillageIds.value.includes(scopeId.value))scopeId.value=allowedVillages.value[0]?.id||''
    if(!canRead.value)throw new Error('Tidak ada cakupan wilayah atau kewenangan yang sesuai.')
    let query=db.from(m.table).select(moduleKey.value==='antrean'?'*,service_requests(status,ticket_number)':'*').order(m.orderBy,{ascending:m.ascending??false}).limit(rowLimit)
    if(moduleKey.value==='antrean')query=query.eq('queue_date',queueDate.value||today()).order('queue_number',{ascending:true})
    if(m.scope==='village'&&scopeId.value)query=query.eq('village_id',scopeId.value)
    if(m.filter)query=query.eq(m.filter.key,m.filter.value)
    if(isExecutiveApproval.value)query=query.eq('status','verified')
    const result=await query
    if(seq!==sequence)return
    rows.value=unwrap(result)||[]
    if(canWrite.value&&scopeId.value&&['penduduk','keluarga','template-surat'].includes(moduleKey.value)){
      if(['penduduk','keluarga'].includes(moduleKey.value)){
        const n=await db.from('neighborhoods').select('id,name,code,parent_id,kind,active').eq('village_id',scopeId.value).eq('active',true).order('code')
        if(seq!==sequence)return
        neighborhoods.value=unwrap(n)||[]
      }
      if(moduleKey.value==='penduduk'){
        const h=await db.from('households').select('id,reference_number,neighborhood_id,active').eq('village_id',scopeId.value).eq('active',true).limit(1000)
        if(seq!==sequence)return
        households.value=unwrap(h)||[]
      }
      if(moduleKey.value==='template-surat'){
        const s=await db.from('service_types').select('id,name').eq('village_id',scopeId.value).order('name')
        if(seq!==sequence)return
        serviceTypes.value=unwrap(s)||[]
      }
    }
  }catch(e){if(seq===sequence){rows.value=[];error.value=e instanceof Error?e.message:'Data gagal dimuat.'}}
  finally{if(seq===sequence)busy.value=false}
}
function changeScope(){pageIndex.value=0;void load()}
function canEdit(row:Row){
  const m=config.value
  if(!m)return false
  if(moduleKey.value==='settings')return ['portal_name','maintenance_message'].includes(row.key)&&canFor('settings.manage',null)
  if(!m.fields||!m.writePermission||!canFor(m.writePermission,row.village_id||null))return false
  return !['cms','ai'].includes(m.workflow||'')||row.status==='draft'
}
function openEditor(row:Row|null=null){
  const m=config.value
  if(!m||saving.value||(!row&&!canWrite.value)||(row&&!canEdit(row)))return
  closeDetail();editRecord.value=row;form.value={};extra.value={neighborhood_id:'',household_id:'',service_type_id:'',version:1};demoConfirmed.value=false
  if(moduleKey.value==='settings'){form.value.value=String(row?.value??'')}
  else for(const f of m.fields||[]){const v=row?.[f.key]??f.default??(f.type==='checkbox'?false:'');form.value[f.key]=f.type==='json'&&typeof v!=='string'?JSON.stringify(v,null,2):v}
  if(m.workflow==='cms'){
    extra.value.event_date=String(row?.metadata?.event_date||'')
    extra.value.event_time=String(row?.metadata?.event_time||'')
    extra.value.location=String(row?.metadata?.location||'')
    extra.value.organizer=String(row?.metadata?.organizer||'')
  }
  editorOpen.value=true;error.value='';success.value=''
}
function fieldValue(f:AdminField){
  const v=form.value[f.key]
  if(f.type==='checkbox')return Boolean(v)
  if(v===undefined||v===null||v===''){
    if(f.required)throw new Error(`Lengkapi ${f.label}.`)
    if(['number','date','url'].includes(f.type))return null
    if(f.type==='select')return f.options?.includes('unspecified')?'unspecified':undefined
    return ''
  }
  if(f.type==='number'){const n=Number(v);if(!Number.isFinite(n)||(f.min!==undefined&&n<f.min)||(f.max!==undefined&&n>f.max))throw new Error(`${f.label} tidak valid.`);return n}
  if(f.type==='json'){try{return JSON.parse(String(v))}catch{throw new Error(`${f.label} bukan JSON yang valid.`)}}
  if(f.type==='url'){let url:URL;try{url=new URL(String(v))}catch{throw new Error(`${f.label} tidak valid.`)}if(url.protocol!=='https:')throw new Error('Gunakan URL HTTPS.');return url.href}
  if(f.type==='select'&&!f.options?.includes(String(v)))throw new Error(`${f.label} tidak valid.`)
  return String(v).trim()
}
async function mutate(operation:()=>Promise<void>){
  if(saving.value)return
  saving.value=true;error.value='';success.value=''
  try{await operation()}catch(e){error.value=e instanceof Error?e.message:'Operasi gagal.'}finally{saving.value=false}
}
async function saveRecord(){await mutate(async()=>{
  const m=config.value,row=editRecord.value,db=requireBackend()
  if(!m||(!row&&!canWrite.value)||(row&&!canEdit(row)))throw new Error('Akses perubahan ditolak.')
  if(!demoConfirmed.value)throw new Error('Konfirmasikan bahwa data bersifat sintetis.')
  const id=row?.id||null,village=row?.village_id||(m.scope==='global'?null:scopeId.value)
  const payload:Row={}
  for(const f of m.fields||[]){const v=fieldValue(f);if(v!==undefined)payload[f.key]=v}
  if(moduleKey.value==='settings')unwrap(await db.rpc('update_system_setting',{p_key:row?.key,p_value:form.value.value}))
  else if(m.workflow==='cms')unwrap(await db.rpc('save_cms_entry',{p_id:id,p_village_id:village,p_kind:m.filter?.value||payload.kind,p_slug:payload.slug,p_title:payload.title,p_summary:payload.summary||'',p_body:payload.body||'',p_cover_url:payload.cover_url||null,p_seo_title:payload.seo_title??row?.seo_title??'',p_seo_description:payload.seo_description??row?.seo_description??'',p_metadata:(m.filter?.value||payload.kind)==='event'?{...row?.metadata,event_date:extra.value.event_date||'',event_time:extra.value.event_time||'',location:String(extra.value.location||'').trim(),organizer:String(extra.value.organizer||'').trim()}:row?.metadata||{}}))
  else if(moduleKey.value==='media')unwrap(await db.rpc('save_cms_media',{p_id:id,p_village_id:village,p_title:payload.title,p_source_url:payload.source_url,p_media_type:payload.media_type,p_alt_text:payload.alt_text||'',p_credit:payload.credit||'',p_active:payload.active}))
  else if(m.workflow==='ai')unwrap(await db.rpc('save_ai_knowledge',{p_id:id,p_village_id:village,p_title:payload.title,p_category:payload.category,p_content:payload.content,p_source_url:payload.source_url,p_source_date:payload.source_date||null}))
  else if(id){unwrap(await db.from(m.table).update(payload).eq('id',id).eq('village_id',village).select('id').single())}
  else{
    payload.village_id=village
    if(['penduduk','keluarga'].includes(moduleKey.value)){if(!activeRt.value.some(n=>n.id===extra.value.neighborhood_id))throw new Error('Pilih RT aktif.');payload.neighborhood_id=extra.value.neighborhood_id}
    if(moduleKey.value==='penduduk'){if(!availableHouseholds.value.some(h=>h.id===extra.value.household_id))throw new Error('Pilih keluarga sesuai RT.');payload.household_id=extra.value.household_id}
    if(moduleKey.value==='template-surat'){if(!serviceTypes.value.some(s=>s.id===extra.value.service_type_id)||!Number.isInteger(Number(extra.value.version))||Number(extra.value.version)<1)throw new Error('Pilih layanan dan versi yang valid.');payload.service_type_id=extra.value.service_type_id;payload.version=Number(extra.value.version)}
    unwrap(await db.from(m.table).insert(payload).select('id').single())
  }
  closeEditor();await load();if(!error.value)success.value='Perubahan berhasil disimpan.'
})}
function openDetail(row:Row){if(saving.value)return;closeEditor();selected.value=row;action.value='';note.value='';scheduleDate.value='';progress.value=Number(row.progress||0);eventDate.value=today();publish.value=Boolean(row.published);error.value='';success.value=''}
async function runWorkflow(){await mutate(async()=>{
  const r=selected.value,m=config.value,a=action.value,db=requireBackend()
  if(!r||!m||!availableActions.value.some(item=>item.value===a))throw new Error('Tindakan tidak diizinkan.')
  if(!demoConfirmed.value)throw new Error('Konfirmasikan penggunaan data sintetis.')
  if(m.workflow==='service')unwrap(await db.rpc('transition_service_request',{p_request_id:r.id,p_next_status:a,p_note:note.value}))
  else if(m.workflow==='complaint')unwrap(await db.rpc('transition_complaint',{p_complaint_id:r.id,p_next_status:a,p_note:note.value}))
  else if(m.workflow==='cms'){
    const time=a==='scheduled'?new Date(scheduleDate.value+'+07:00'):null
    if(time&&(Number.isNaN(time.getTime())||time.getTime()<=Date.now()))throw new Error('Pilih waktu publikasi mendatang.')
    unwrap(await db.rpc('transition_cms_entry',{p_id:r.id,p_next_status:a,p_publish_at:time?.toISOString()||null}))
  }else if(m.workflow==='project')unwrap(await db.rpc('record_project_update',{p_project_id:r.id,p_progress:a==='completed'?100:Number(progress.value),p_status:a,p_description:note.value,p_photo_url:null,p_published:publish.value}))
  else if(m.workflow==='business')unwrap(await db.rpc('moderate_business',{p_business_id:r.id,p_next_status:a,p_publish:a==='approved'&&publish.value}))
  else if(m.workflow==='population')unwrap(await db.rpc('record_population_event',{p_resident_id:r.id,p_event_type:a,p_event_date:eventDate.value,p_note:note.value}))
  else if(m.workflow==='ai')unwrap(await db.rpc('review_ai_knowledge',{p_id:r.id,p_next_status:a}))
  closeDetail();await load();if(!error.value)success.value='Tindakan berhasil diproses.'
})}
watch(()=>route.name,()=>{scopeId.value='';search.value='';statusFilter.value=isExecutiveApproval.value?'verified':'all';queueDate.value=today();pageIndex.value=0;void load()},{immediate:true})
watch([search,statusFilter],()=>{pageIndex.value=0})
</script>

<template>
  <section class="ad-page">
  <template v-if="config">
    <header class="ad-heading"><div><span class="ad-eyebrow">PAMULANG DIGITAL / ADMINISTRATION</span><h1>{{config.title}}</h1><p>{{config.description}}</p></div><div class="ad-actions"><RouterLink v-if="moduleKey==='penduduk'&&canWrite" to="/admin/penduduk/impor" class="ad-button secondary" style="text-decoration:none">Impor CSV</RouterLink><button class="ad-button secondary" :disabled="busy||saving" @click="load"><RefreshCw :size="16"/> Muat ulang</button><button v-if="canWrite&&config.fields&&scopeId||canWrite&&config.fields&&config.scope==='global'" class="ad-button primary" :disabled="busy||saving" @click="openEditor()"><Plus :size="18"/> Tambah data</button></div></header>
    <div v-if="config.note" class="ad-notice"><ShieldCheck :size="18"/><span>{{config.note}}</span></div>
    <div v-if="error" class="ad-alert danger" role="alert"><AlertCircle :size="19"/><span>{{error}}</span></div>
    <div v-if="success" class="ad-alert success" role="status"><CheckCircle2 :size="19"/><span>{{success}}</span></div>
    <div class="ad-toolbar">
      <label class="ad-search"><Search :size="18"/><input v-model="search" placeholder="Cari data..." aria-label="Cari data"/></label>
      <label v-if="config.scope==='village'" class="ad-filter"><span>Wilayah</span><select v-model="scopeId" :disabled="busy||saving" @change="changeScope"><option v-if="hasGlobalScope" value="">Semua wilayah</option><option v-if="!allowedVillages.length&&!hasGlobalScope" value="">Wilayah belum tersedia</option><option v-for="v in allowedVillages" :key="v.id" :value="v.id">{{v.name}}</option></select></label>
      <label v-if="statusKey&&!isExecutiveApproval" class="ad-filter"><span>Status</span><select v-model="statusFilter"><option value="all">Semua status</option><option v-for="s in statusOptions" :key="s" :value="s">{{label(s)}}</option></select></label>
    </div>
    <label v-if="moduleKey==='antrean'" class="ad-filter"><span>Tanggal antrean (WIB)</span><input v-model="queueDate" type="date" :disabled="busy||saving" @change="changeScope" style="min-width:0;background:transparent;color:inherit;border:0;padding:10px;font:inherit"/></label>
    <div class="ad-metrics"><article class="ad-stat"><span>Data dimuat</span><strong>{{busy||error?'--':rows.length.toLocaleString('id-ID')}}</strong><small>Maksimum {{rowLimit}} data</small></article><article class="ad-stat"><span>Hasil pencarian</span><strong>{{busy||error?'--':filteredRows.length.toLocaleString('id-ID')}}</strong><small>Berdasarkan filter aktif</small></article><article class="ad-stat"><span>Hak akses</span><strong class="ad-access">{{canWrite?'Kelola data':canRead?'Lihat data':'Terbatas'}}</strong><small>Role dan cakupan wilayah</small></article></div>
    <article class="ad-card ad-table-card">
      <div class="ad-card-header"><div><h2>Daftar {{config.title.toLowerCase()}}</h2><p>Data demonstrasi dari database terhubung.</p></div><ClipboardList :size="21"/></div>
      <div v-if="busy" class="ad-empty" role="status"><LoaderCircle :size="30" class="ad-spin"/><strong>Memuat data</strong><span>Memeriksa koneksi dan cakupan akses.</span></div>
      <div v-else-if="!canRead" class="ad-empty"><ShieldCheck :size="32"/><strong>Akses belum tersedia</strong><span>Periksa penugasan role dan wilayah.</span></div>
      <div v-else-if="error&&!rows.length" class="ad-empty"><AlertCircle :size="30"/><strong>Data gagal dimuat</strong><button class="ad-button secondary" @click="load">Coba kembali</button></div>
      <div v-else-if="!pagedRows.length" class="ad-empty"><Inbox :size="32"/><strong>Tidak ada data</strong><span>Belum ada data atau tidak sesuai dengan pencarian.</span></div>
      <div v-else class="ad-table-wrap" tabindex="0" aria-label="Tabel data administrasi"><table><thead><tr><th v-for="col in config.columns" :key="col.key" scope="col">{{col.label}}</th><th scope="col">Tindakan</th></tr></thead><tbody><tr v-for="(row,index) in pagedRows" :key="row.id||row.key||row.code||index"><td v-for="col in config.columns" :key="col.key"><span v-if="col.format==='status'||col.format==='boolean'" class="ad-status" :data-status="String(row[col.key])">{{displayCell(row,col)}}</span><span v-else-if="col.format==='percent'" class="ad-progress-cell"><progress :value="Number(row[col.key])" max="100" :aria-label="col.label"></progress>{{displayCell(row,col)}}</span><span v-else class="ad-cell-text">{{displayCell(row,col)}}</span></td><td><div class="ad-row-actions"><button class="ad-icon-button" type="button" aria-label="Lihat detail" title="Lihat detail" :disabled="saving" @click="openDetail(row)"><Eye :size="17"/></button><button v-if="canEdit(row)" class="ad-icon-button" type="button" aria-label="Edit data" title="Edit data" :disabled="saving" @click="openEditor(row)"><Pencil :size="16"/></button></div></td></tr></tbody></table></div>
      <div v-if="!busy&&canRead&&!error" class="ad-pagination"><span>{{filteredRows.length}} hasil dari {{rows.length}} data dimuat</span><div class="ad-actions"><button class="ad-icon-button" :disabled="pageIndex===0" aria-label="Halaman sebelumnya" @click="pageIndex--"><ChevronLeft :size="18"/></button><span>{{pageIndex+1}} / {{totalPages}}</span><button class="ad-icon-button" :disabled="pageIndex+1>=totalPages" aria-label="Halaman berikutnya" @click="pageIndex++"><ChevronRight :size="18"/></button></div></div>
    </article>
    <section v-if="editorOpen" class="ad-card ad-editor" aria-labelledby="ad-editor-title">
      <div class="ad-card-header"><div><h2 id="ad-editor-title">{{editRecord?'Edit data':'Tambah data baru'}}</h2><p>Gunakan informasi sintetis, bukan data warga sebenarnya.</p></div><button class="ad-icon-button" aria-label="Tutup formulir" :disabled="saving" @click="closeEditor"><X :size="20"/></button></div>
      <form class="ad-form" @submit.prevent="saveRecord">
        <template v-if="!editRecord&&['penduduk','keluarga'].includes(moduleKey)"><label>RT<select v-model="extra.neighborhood_id" required @change="extra.household_id=''"><option disabled value="">Pilih RT aktif</option><option v-for="n in activeRt" :key="n.id" :value="n.id">{{n.name}} / {{neighborhoods.find(p=>p.id===n.parent_id)?.name||'RW'}}</option></select></label><label v-if="moduleKey==='penduduk'">Keluarga<select v-model="extra.household_id" required><option disabled value="">Pilih keluarga</option><option v-for="h in availableHouseholds" :key="h.id" :value="h.id">{{h.reference_number}}</option></select></label></template>
        <template v-if="!editRecord&&moduleKey==='template-surat'"><label>Jenis pelayanan<select v-model="extra.service_type_id" required><option disabled value="">Pilih pelayanan</option><option v-for="s in serviceTypes" :key="s.id" :value="s.id">{{s.name}}</option></select></label><label>Versi template<input v-model.number="extra.version" type="number" min="1" step="1" required/></label></template>
        <label v-if="moduleKey==='settings'">Nilai pengaturan<input v-model="form.value" maxlength="300" :required="editRecord?.key==='portal_name'"/></label>
        <template v-for="field in config.fields||[]" :key="field.key">
          <label v-if="field.type==='checkbox'" class="ad-check"><input v-model="form[field.key]" type="checkbox"/><span>{{field.label}}</span></label>
          <label v-else><span>{{field.label}} <small v-if="field.required">(wajib)</small></span><textarea v-if="field.type==='textarea'||field.type==='json'" v-model="form[field.key]" :required="field.required" :maxlength="field.maxLength" :rows="field.type==='json'?8:4" :class="{'ad-code':field.type==='json'}"></textarea><select v-else-if="field.type==='select'" v-model="form[field.key]" :required="field.required" :disabled="Boolean(editRecord&&field.key==='kind')"><option value="">Pilih opsi</option><option v-for="option in field.options" :key="option" :value="option">{{label(option)}}</option></select><input v-else v-model="form[field.key]" :type="field.type" :required="field.required" :min="field.min" :max="field.max" :maxlength="field.maxLength" :step="field.type==='number'?'any':undefined"/></label>
        </template>
        <template v-if="config.workflow==='cms'&&(moduleKey==='agenda'||form.kind==='event')">
          <h3>Informasi kegiatan</h3>
          <label>Tanggal kegiatan<input v-model="extra.event_date" type="date" required/></label>
          <label>Jam kegiatan (WIB)<input v-model="extra.event_time" type="time"/></label>
          <label>Lokasi kegiatan<input v-model="extra.location" maxlength="300" required/></label>
          <label>Penyelenggara<input v-model="extra.organizer" maxlength="200" required/></label>
        </template>
        <label class="ad-check"><input v-model="demoConfirmed" type="checkbox" required/><span>Saya memastikan data ini bersifat sintetis dan sesuai dengan kewenangan saya.</span></label>
        <div v-if="error" class="ad-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div>
        <div class="ad-actions"><button type="button" class="ad-button secondary" :disabled="saving" @click="closeEditor">Batal</button><button type="submit" class="ad-button primary" :disabled="saving"><LoaderCircle v-if="saving" :size="17" class="ad-spin"/><Save v-else :size="17"/>{{saving?'Menyimpan...':'Simpan perubahan'}}</button></div>
      </form>
    </section>
    <section v-if="selected" class="ad-card ad-detail" aria-labelledby="ad-detail-title">
      <div class="ad-card-header"><div><h2 id="ad-detail-title">Detail data</h2><p>{{selected.title||selected.name||selected.full_name||selected.reference_number||selected.ticket_number||selected.key||config.title}}</p></div><button class="ad-icon-button" aria-label="Tutup detail" :disabled="saving" @click="closeDetail"><X :size="20"/></button></div>
      <dl class="ad-detail-grid"><template v-for="col in config.columns" :key="col.key"><div><dt>{{col.label}}</dt><dd>{{displayCell(selected,col)}}</dd></div></template><div v-if="selected.description&&!config.columns.some(c=>c.key==='description')" class="ad-full"><dt>Deskripsi</dt><dd>{{selected.description}}</dd></div><div v-if="selected.body" class="ad-full"><dt>Isi konten</dt><dd>{{selected.body}}</dd></div><div v-if="selected.content" class="ad-full"><dt>Isi referensi</dt><dd>{{selected.content}}</dd></div><div v-if="selected.revision_note" class="ad-full"><dt>Catatan revisi</dt><dd>{{selected.revision_note}}</dd></div><div v-if="selected.resolution_note" class="ad-full"><dt>Hasil tindak lanjut</dt><dd>{{selected.resolution_note}}</dd></div><div v-if="selected.changed_fields" class="ad-full"><dt>Atribut yang berubah</dt><dd>{{selected.changed_fields.join(', ')||'Tidak tersedia'}}</dd></div></dl>
      <button v-if="canEdit(selected)" class="ad-button secondary" :disabled="saving" @click="openEditor(selected)"><Pencil :size="16"/> Edit data</button>
      <CmsRevisionHistory v-if="config.workflow==='cms'&&selected.id&&selected.village_id" :key="selected.id" :entry-id="selected.id" :village-id="selected.village_id"/>
      <BusinessProducts v-if="moduleKey==='umkm'&&selected.id&&selected.village_id" :key="selected.id" :business-id="selected.id" :village-id="selected.village_id" :business-published="selected.published" :consent-confirmed="selected.consent_confirmed" :moderation-status="selected.moderation_status"/>
      <ComplaintAssignment v-if="moduleKey==='pengaduan'&&selected.id&&selected.village_id" :key="selected.id" :complaint-id="selected.id" :village-id="selected.village_id" :status="selected.status" :assigned-to="selected.assigned_to||null" :priority="selected.priority" @changed="load"/>
      <BudgetRealizations v-if="moduleKey==='anggaran'&&selected.id&&selected.village_id" :key="selected.id" :budget-id="selected.id" :village-id="selected.village_id"/>
      <ServiceRequirements v-if="moduleKey==='katalog-layanan'&&selected.id&&selected.village_id" :key="selected.id" :service-id="selected.id" :village-id="selected.village_id"/>
      <ServiceQueue v-if="moduleKey==='layanan'&&selected.id&&selected.village_id" :key="selected.id" :request-id="selected.id" :village-id="selected.village_id" :request-status="selected.status" :readonly="isExecutiveApproval"/>
      <ServiceQueue v-if="moduleKey==='antrean'&&selected.request_id&&selected.village_id" :key="selected.request_id" :request-id="selected.request_id" :village-id="selected.village_id" :request-status="selected.service_requests?.status" @changed="load"/>
      <form v-if="availableActions.length" class="ad-form ad-workflow" @submit.prevent="runWorkflow"><h3>Workflow tindak lanjut</h3><label>Tindakan<select v-model="action" required><option disabled value="">Pilih tindakan</option><option v-for="a in availableActions" :key="a.value" :value="a.value">{{a.label}}</option></select></label>
        <label v-if="config.workflow==='cms'&&action==='scheduled'">Waktu publikasi (WIB)<input v-model="scheduleDate" type="datetime-local" required/></label>
        <template v-if="config.workflow==='project'"><label>Progres (%)<input v-model.number="progress" type="number" min="0" max="100" step="1" required :disabled="action==='completed'"/></label><label class="ad-check"><input v-model="publish" type="checkbox"/>Publikasikan pembaruan</label></template>
        <label v-if="config.workflow==='population'">Tanggal peristiwa<input v-model="eventDate" type="date" :max="today()" required/></label>
        <label v-if="config.workflow==='business'&&action==='approved'" class="ad-check"><input v-model="publish" type="checkbox"/>Publikasikan usaha yang telah memperoleh persetujuan</label>
        <label v-if="['service','complaint','project','population'].includes(config.workflow||'')">Catatan tindak lanjut<textarea v-model="note" :maxlength="config.workflow==='project'?5000:config.workflow==='complaint'?3000:2000" :required="config.workflow==='project'||['needs_revision','approved','rejected','resolved','needs_information','referred','correction'].includes(action)" rows="4"></textarea></label>
        <label class="ad-check"><input v-model="demoConfirmed" type="checkbox" required/>Saya mengonfirmasi tindakan pada data simulasi ini.</label><div v-if="error" class="ad-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div><div class="ad-actions"><button type="button" class="ad-button secondary" :disabled="saving" @click="closeDetail">Batal</button><button type="submit" class="ad-button primary" :disabled="saving||!action"><LoaderCircle v-if="saving" :size="17" class="ad-spin"/>{{saving?'Memproses...':'Konfirmasi tindakan'}}</button></div>
      </form>
    </section>
  </template>
  <article v-else class="ad-card ad-empty"><Inbox :size="32"/><strong>Modul belum tersedia</strong><span>Konfigurasi untuk halaman ini belum diimplementasikan.</span></article>
</section>
</template>

<style scoped>
.ad-page{display:grid;gap:22px;min-width:0}.ad-heading,.ad-card-header,.ad-toolbar,.ad-actions,.ad-pagination{display:flex;align-items:center;gap:12px;flex-wrap:wrap}.ad-heading,.ad-card-header,.ad-pagination{justify-content:space-between}.ad-heading>div:first-child,.ad-card-header>div:first-child{min-width:0}.ad-eyebrow{font-size:10px;font-weight:700;letter-spacing:.12em;color:var(--primary,#047857)}.ad-heading h1{font-size:clamp(26px,3vw,38px);font-weight:700;letter-spacing:-.045em;line-height:1.15;margin:8px 0}.ad-heading p,.ad-card-header p{font-size:13px;color:var(--muted,#68686d);line-height:1.65;margin:6px 0;overflow-wrap:anywhere}.ad-card-header h2{font-size:18px;font-weight:650;letter-spacing:-.025em;margin:0}.ad-card-header>svg{color:var(--muted,#68686d);flex-shrink:0}.ad-card,.ad-stat{background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:17px;min-width:0}.ad-card{padding:22px}.ad-button,.ad-icon-button{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:44px;border-radius:11px;font:inherit;font-size:12px;font-weight:600;cursor:pointer;line-height:1.4;transition:background .15s,border-color .15s;box-sizing:border-box}.ad-button{padding:11px 16px;border:1px solid transparent;text-decoration:none}.ad-button.primary{background:#047857;color:#fff}.ad-button.primary:hover{background:#065f46}.ad-button.secondary,.ad-icon-button{background:var(--surface,#fff);color:var(--text,#1d1d1f);border:1px solid var(--border,#e5e5ea)}.ad-button.secondary:hover,.ad-icon-button:hover{background:var(--bg,#f5f5f7);border-color:#a7b0ad}.ad-button:disabled,.ad-icon-button:disabled{opacity:.45;cursor:not-allowed}.ad-icon-button{width:42px;min-width:42px;padding:8px}.ad-button svg,.ad-icon-button svg{flex-shrink:0}.ad-notice,.ad-alert{display:flex;align-items:flex-start;gap:11px;font-size:13px;line-height:1.6;padding:14px 16px;border-radius:12px;overflow-wrap:anywhere}.ad-notice{background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);color:var(--muted,#68686d)}.ad-notice svg{color:var(--primary,#047857)}.ad-alert.danger{background:#fee2e2;color:#991b1b}.ad-alert.success{background:#d1fae5;color:#065f46}.ad-notice svg,.ad-alert svg{flex-shrink:0;margin-top:2px}.ad-toolbar{align-items:stretch}.ad-search{display:flex;align-items:center;gap:10px;flex:1;min-width:min(220px,100%);padding:0 14px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:11px}.ad-search>svg{flex-shrink:0;color:var(--muted,#68686d)}.ad-search input{width:100%;min-width:0;padding:14px 0;background:transparent;border:0;color:inherit;font:inherit;font-size:13px;outline:none}.ad-filter{display:flex;align-items:center;gap:9px;padding:0 12px;min-height:46px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:11px;font-size:12px}.ad-filter>span{color:var(--muted,#68686d);font-weight:500}.ad-filter select{border:0;background:transparent;color:inherit;font:inherit;font-weight:600;min-width:0;max-width:210px;padding:10px 3px}.ad-metrics{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:15px}.ad-stat{padding:21px;display:grid;gap:9px}.ad-stat>span{font-size:12px;font-weight:500;color:var(--muted,#68686d)}.ad-stat strong{font-size:30px;line-height:1.2;font-variant-numeric:tabular-nums;letter-spacing:-.035em;overflow-wrap:anywhere}.ad-stat strong.ad-access{font-size:22px;color:var(--primary,#047857)}.ad-stat small{font-size:11px;line-height:1.5;color:var(--muted,#68686d)}.ad-table-card{padding:0;overflow:hidden}.ad-table-card>.ad-card-header{padding:22px}.ad-table-wrap{overflow:auto;width:100%;scrollbar-width:thin;border-top:1px solid var(--border,#e5e5ea)}.ad-table-wrap table{width:100%;min-width:680px;border-collapse:collapse;text-align:left;font-size:13px}.ad-table-wrap th{padding:13px 16px;white-space:nowrap;text-align:left;font-size:11px;color:var(--muted,#68686d);background:var(--bg,#f5f5f7);font-weight:650;border-bottom:1px solid var(--border,#e5e5ea)}.ad-table-wrap td{padding:14px 16px;border-bottom:1px solid var(--border,#e5e5ea);vertical-align:middle;line-height:1.55}.ad-table-wrap tbody tr:hover{background:var(--bg,#f5f5f7)}.ad-table-wrap tbody tr:last-child td{border-bottom:0}.ad-cell-text{display:block;max-width:300px;min-width:65px;white-space:normal;overflow-wrap:anywhere;max-height:85px;overflow:auto}.ad-row-actions{display:flex;align-items:center;gap:7px}.ad-status{display:inline-flex;align-items:center;max-width:160px;font-size:11px;font-weight:600;line-height:1.5;padding:5px 9px;border-radius:7px;background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f);overflow-wrap:anywhere}.ad-status:is([data-status=completed],[data-status=resolved],[data-status=approved],[data-status=published],[data-status=active],[data-status=true],[data-status=served]){background:#d1fae5;color:#065f46}.ad-status:is([data-status=needs_revision],[data-status=needs_information],[data-status=delayed],[data-status=waiting],[data-status=high]){background:#fef3c7;color:#92400e}.ad-status:is([data-status=rejected],[data-status=cancelled],[data-status=urgent],[data-status=deceased]){background:#fee2e2;color:#991b1b}.ad-status:is([data-status=in_review],[data-status=in_progress],[data-status=verified],[data-status=scheduled],[data-status=called]){background:#dbeafe;color:#1e40af}.ad-progress-cell{display:flex;align-items:center;gap:10px;min-width:120px;font-size:12px;font-weight:600}.ad-progress-cell progress{width:70px;height:7px;accent-color:#047857;border:0;border-radius:5px;overflow:hidden}.ad-progress-cell progress::-webkit-progress-bar{background:var(--border,#e5e5ea)}.ad-progress-cell progress::-webkit-progress-value{background:#047857;border-radius:5px}.ad-pagination{padding:17px 22px;border-top:1px solid var(--border,#e5e5ea);font-size:12px;color:var(--muted,#68686d)}.ad-empty{display:grid;justify-items:center;gap:11px;text-align:center;min-width:0;padding:60px 20px;color:var(--muted,#68686d);font-size:13px;line-height:1.5}.ad-empty strong{font-size:16px;color:var(--text,#1d1d1f)}.ad-empty>svg{color:var(--muted,#68686d)}.ad-editor,.ad-detail{scroll-margin-top:90px}.ad-editor .ad-card-header,.ad-detail .ad-card-header{margin-bottom:22px}.ad-form{display:grid;gap:18px;max-width:850px}.ad-form label{display:grid;gap:8px;font-size:13px;font-weight:600;min-width:0}.ad-form label small{font-weight:400;color:var(--muted,#68686d)}.ad-form input:not([type=checkbox]),.ad-form select,.ad-form textarea{width:100%;min-width:0;padding:12px 14px;min-height:46px;background:var(--bg,#f5f5f7);border:1px solid var(--border,#e5e5ea);border-radius:11px;font:inherit;font-size:14px;font-weight:400;color:inherit;box-sizing:border-box}.ad-form textarea{resize:vertical;line-height:1.65}.ad-form input:disabled,.ad-form select:disabled{opacity:.65}.ad-form .ad-code{font-family:Consolas,monospace;font-size:12px;tab-size:2}.ad-form .ad-check{display:flex;align-items:flex-start;gap:10px;font-size:12px;font-weight:400;line-height:1.65;color:var(--muted,#68686d)}.ad-check input{width:18px;height:18px;accent-color:#047857;flex-shrink:0;margin:2px 0 0}.ad-form .ad-actions{justify-content:flex-end}.ad-detail-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px 24px;margin:0 0 24px}.ad-detail-grid>div{display:grid;align-content:start;gap:6px;min-width:0}.ad-detail-grid dt{font-size:11px;font-weight:600;color:var(--muted,#68686d)}.ad-detail-grid dd{margin:0;font-size:14px;line-height:1.65;white-space:pre-wrap;overflow-wrap:anywhere}.ad-detail-grid .ad-full{grid-column:1/-1}.ad-workflow{border-top:1px solid var(--border,#e5e5ea);margin-top:24px;padding-top:24px}.ad-workflow h3{font-size:16px;font-weight:650;margin:0}.ad-spin{animation:ad-rotate 1s linear infinite}@keyframes ad-rotate{to{transform:rotate(360deg)}}.ad-page :is(button,a,input,select,textarea,[tabindex]):focus-visible,.ad-search:focus-within{outline:2px solid #059669;outline-offset:3px}.ad-search input:focus-visible{outline:none}@media(min-width:1500px){.ad-stat{padding:25px}}@media(max-width:760px){.ad-page{gap:16px}.ad-heading{align-items:flex-start}.ad-heading .ad-actions{width:100%}.ad-heading .ad-actions .ad-button{flex:1}.ad-card{padding:16px}.ad-table-card{padding:0}.ad-table-card>.ad-card-header,.ad-pagination{padding:16px}.ad-metrics{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}.ad-stat{padding:15px}.ad-stat:last-child{grid-column:1/-1}.ad-stat strong{font-size:26px}.ad-stat strong.ad-access{font-size:20px}.ad-filter{flex:1;justify-content:space-between;min-width:0}.ad-filter select{max-width:70%}.ad-search{flex-basis:100%}.ad-detail-grid{grid-template-columns:1fr;gap:14px}.ad-form .ad-actions .ad-button{flex:1}.ad-pagination{justify-content:center}.ad-pagination>span{width:100%;text-align:center}.ad-table-wrap td,.ad-table-wrap th{padding:12px}.ad-empty{padding:40px 16px}}@media(max-width:360px){.ad-heading h1{font-size:25px}.ad-toolbar{gap:8px}.ad-filter{flex-basis:100%}.ad-stat strong{font-size:23px}.ad-button{padding:10px 12px}}@media(prefers-reduced-motion:reduce){.ad-spin{animation:none}.ad-button,.ad-icon-button{transition:none}}
</style>
