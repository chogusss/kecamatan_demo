<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { Users, House, FileText, MessageSquare, Clock, Wallet, Building2, Store, Star, RefreshCw, Download, ShieldCheck, AlertCircle, LoaderCircle, ArrowUpRight, ChartNoAxesCombined, Inbox } from 'lucide-vue-next'
import { use } from 'echarts/core'
import { CanvasRenderer } from 'echarts/renderers'
import { BarChart, LineChart, PieChart } from 'echarts/charts'
import { GridComponent, TooltipComponent, LegendComponent, AriaComponent } from 'echarts/components'
import VChart from 'vue-echarts'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'

use([CanvasRenderer,BarChart,LineChart,PieChart,GridComponent,TooltipComponent,LegendComponent,AriaComponent])

type Metrics = Record<string,number|null>
type Scope = {key:string;village_id:string;neighborhood_id:string|null;label:string}
type Summary = {village_id:string;village_name:string;neighborhood_id:string|null;neighborhood_name:string|null;generated_at:string;timezone:string;is_demo:boolean;services:Metrics|null;complaints:Metrics|null;population:Metrics|null;budget:Metrics|null;projects:Metrics|null;businesses:Metrics|null;satisfaction:Metrics|null;monthly:{month:string;services:number|null;complaints:number|null}[];can_export:boolean}
const auth=useAuthStore()
const route=useRoute()
const scopes=ref<Scope[]>([]),scopeKey=ref(''),summary=ref<Summary|null>(null)
const loading=ref(false),error=ref(''),exporting=ref(false),exportError=ref('')
let sequence=0
const isCommunity=computed(()=>route.path.startsWith('/community'))
const isExecutive=computed(()=>route.path.startsWith('/executive'))
const isReport=computed(()=>route.name==='admin-laporan')
const isAnalytics=computed(()=>route.name==='admin-analitik')
const heading=computed(()=>isCommunity.value?'Ringkasan wilayah RT/RW':isExecutive.value?'Dashboard eksekutif':isReport.value?'Laporan wilayah':isAnalytics.value?'Analitik wilayah':'Ringkasan administrasi')
const description=computed(()=>isCommunity.value?'Pantau indikator agregat sesuai penugasan lingkungan.':isExecutive.value?'Pantau kinerja pelayanan, SLA, kepuasan warga, dan pembangunan.':'Indikator operasional dan statistik wilayah berdasarkan data demonstrasi.')
const number=(value:unknown)=>value===null||value===undefined?'Tidak tersedia':Number(value).toLocaleString('id-ID',{maximumFractionDigits:2})
const percent=(value:unknown)=>value===null||value===undefined?'Tidak tersedia':`${number(value)}%`
const currency=(value:unknown)=>value===null||value===undefined?'Tidak tersedia':new Intl.NumberFormat('id-ID',{style:'currency',currency:'IDR',maximumFractionDigits:0}).format(Number(value))
const hours=(value:unknown)=>value===null||value===undefined?'Tidak tersedia':`${number(value)} jam`
const timestamp=(value:string)=>new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeStyle:'short',timeZone:'Asia/Jakarta'}).format(new Date(value))+' WIB'
const selectedScope=computed(()=>scopes.value.find(s=>s.key===scopeKey.value))
const eligiblePermissions=['reports.read','services.read','complaints.read','population.read','budgets.manage','projects.manage','businesses.manage']
const unwrap=(result:{data:any;error:any})=>{if(result.error)throw new Error('Data tidak dapat dimuat. Periksa konfigurasi database dan kewenangan akun.');return result.data}

async function initialize(){
  const seq=++sequence
  loading.value=true;error.value='';summary.value=null;scopes.value=[];scopeKey.value=''
  try{
    const assignments=auth.effectiveAssignments.filter(a=>a.village_id&&eligiblePermissions.some(p=>a.permissions.includes(p))&&(isCommunity.value?Boolean(a.neighborhood_id)&&a.permissions.includes('community.access'):!a.neighborhood_id&&(!isExecutive.value||a.permissions.includes('executive.access'))))
    if(!assignments.length)return
    const db=requireBackend()
    const ids=[...new Set(assignments.map(a=>a.village_id as string))]
    const villages=unwrap(await db.from('villages').select('id,name').eq('active',true).eq('is_demo',true).in('id',ids))||[]
    const neighborhoods=isCommunity.value?unwrap(await db.from('neighborhoods').select('id,name,code,parent_id,kind,village_id').eq('active',true).in('village_id',ids))||[]:[]
    if(seq!==sequence)return
    const list:Scope[]=[]
    for(const a of assignments){
      const village=villages.find((v:any)=>v.id===a.village_id)
      if(!village)continue
      const neighborhood=a.neighborhood_id?neighborhoods.find((n:any)=>n.id===a.neighborhood_id&&n.village_id===a.village_id):null
      if(a.neighborhood_id&&!neighborhood)continue
      const parent=neighborhood?.parent_id?neighborhoods.find((n:any)=>n.id===neighborhood.parent_id):null
      const key=`${village.id}:${neighborhood?.id||'all'}`
      if(!list.some(s=>s.key===key))list.push({key,village_id:village.id,neighborhood_id:neighborhood?.id||null,label:[village.name,parent?.name,neighborhood?.name].filter(Boolean).join(' / ')})
    }
    scopes.value=list.sort((a,b)=>a.label.localeCompare(b.label,'id'))
    scopeKey.value=scopes.value[0]?.key||''
    if(scopeKey.value)await loadSummary()
  }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Gagal memuat wilayah.'}
  finally{if(seq===sequence)loading.value=false}
}
async function loadSummary(){
  const scope=selectedScope.value,seq=++sequence
  summary.value=null;loading.value=true;error.value='';exportError.value=''
  try{
    if(!scope)return
    const data=unwrap(await requireBackend().rpc('get_dashboard_summary',{p_village_id:scope.village_id,p_neighborhood_id:scope.neighborhood_id})) as Summary
    if(!data||data.is_demo!==true||data.village_id!==scope.village_id||data.neighborhood_id!==scope.neighborhood_id)throw new Error('Respons statistik tidak sesuai dengan cakupan demonstrasi.')
    if(seq===sequence)summary.value=data
  }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Statistik gagal dimuat.'}
  finally{if(seq===sequence)loading.value=false}
}
const kpis=computed(()=>{
  const d=summary.value
  if(!d)return []
  return [
    ...(d.population?[{label:'Penduduk aktif',value:number(d.population.residents),detail:`${number(d.population.households)} keluarga aktif`,icon:Users},{label:'Lingkungan aktif',value:number((d.population.rt||0)+(d.population.rw||0)),detail:`${number(d.population.rt)} RT / ${number(d.population.rw)} RW`,icon:House}]:[]),
    ...(d.services?[{label:'Permohonan pelayanan',value:number(d.services.total),detail:`${number(d.services.active)} dalam proses`,icon:FileText},{label:'Kepatuhan SLA',value:percent(d.services.sla_percent),detail:`${number(d.services.overdue)} permohonan melewati target`,icon:Clock}]:[]),
    ...(d.complaints?[{label:'Pengaduan masyarakat',value:number(d.complaints.total),detail:`${number(d.complaints.active)} belum selesai`,icon:MessageSquare}]:[]),
    ...(d.budget?[{label:'Realisasi anggaran',value:percent(d.budget.realization_percent),detail:currency(d.budget.realized),icon:Wallet}]:[]),
    ...(d.projects?[{label:'Program pembangunan',value:number(d.projects.total),detail:`${number(d.projects.completed)} program selesai`,icon:Building2}]:[]),
    ...(d.businesses?[{label:'UMKM terpublikasi',value:number(d.businesses.published),detail:`${number(d.businesses.total)} dalam cakupan data`,icon:Store}]:[]),
    ...(d.satisfaction?[{label:'Kepuasan warga',value:d.satisfaction.average_rating===null?'Tidak tersedia':`${number(d.satisfaction.average_rating)} / 5`,detail:`${number(d.satisfaction.responses)} respons`,icon:Star}]:[])
  ]
})
const monthLabel=(value:string)=>new Intl.DateTimeFormat('id-ID',{month:'short',year:'2-digit',timeZone:'Asia/Jakarta'}).format(new Date(value+'-01T00:00:00+07:00'))
const chartColors=['#047857','#3979b9','#d97706','#7c3aed','#64748b','#0891b2','#be123c','#a3a3a3','#65a30d']
const trendOption=computed(()=>({color:chartColors,aria:{enabled:true},tooltip:{trigger:'axis'},legend:{bottom:0,textStyle:{color:'#787880'}},grid:{left:12,right:18,top:25,bottom:45,containLabel:true},xAxis:{type:'category',data:summary.value?.monthly.map(m=>monthLabel(m.month))||[],axisTick:{show:false}},yAxis:{type:'value',minInterval:1,splitLine:{lineStyle:{color:'#a1a1aa',opacity:.18}}},series:[...(summary.value?.services?[{name:'Pelayanan',type:'line',smooth:true,symbolSize:7,data:summary.value.monthly.map(m=>m.services)}]:[]),...(summary.value?.complaints?[{name:'Pengaduan',type:'bar',barMaxWidth:24,data:summary.value.monthly.map(m=>m.complaints),itemStyle:{borderRadius:[4,4,0,0]}}]:[])]}))
const serviceStatuses=[['submitted','Diajukan'],['in_review','Dalam review'],['needs_revision','Perlu revisi'],['verified','Terverifikasi'],['approved','Disetujui'],['completed','Selesai'],['rejected','Ditolak'],['cancelled','Dibatalkan']]
const complaintStatuses=[['submitted','Diajukan'],['verified','Terverifikasi'],['in_progress','Dalam proses'],['needs_information','Perlu informasi'],['resolved','Diselesaikan'],['closed','Ditutup'],['rejected','Ditolak'],['referred','Dirujuk']]
function pieOption(data:Metrics|null|undefined,items:string[][]){return {color:chartColors,aria:{enabled:true},tooltip:{trigger:'item'},legend:{bottom:0,type:'scroll',textStyle:{color:'#787880'}},series:[{type:'pie',radius:['46%','72%'],center:['50%','44%'],stillShowZeroSum:false,label:{show:false},data:items.map(([key,name])=>({name,value:Number(data?.[key]||0)})).filter(item=>item.value>0)}]}}
const serviceOption=computed(()=>pieOption(summary.value?.services,serviceStatuses))
const complaintOption=computed(()=>pieOption(summary.value?.complaints,complaintStatuses))
const populationOption=computed(()=>pieOption(summary.value?.population,[['male','Laki-laki'],['female','Perempuan'],['unspecified','Tidak ditentukan']]))
const performance=computed(()=>{const d=summary.value;return !d?[]:[...(d.services?[{label:'Pelayanan selesai',value:number(d.services.completed)},{label:'Rata-rata penyelesaian pelayanan',value:hours(d.services.average_completion_hours)},{label:'Pelayanan sesuai SLA',value:`${number(d.services.sla_met)} dari ${number(d.services.sla_eligible)}`}]:[]),...(d.complaints?[{label:'Tingkat penyelesaian pengaduan',value:percent(d.complaints.resolution_percent)},{label:'Pengaduan mendesak aktif',value:number(d.complaints.urgent)},{label:'Rata-rata penanganan pengaduan',value:hours(d.complaints.average_resolution_hours)}]:[]),...(d.projects?[{label:'Rata-rata progres pembangunan',value:percent(d.projects.average_progress)},{label:'Proyek tertunda',value:number(d.projects.delayed)}]:[])]})
watch(()=>route.path,()=>{void initialize()},{immediate:true})
async function exportReport(format:'pdf'|'xlsx'){
  const scope=selectedScope.value
  if(exporting.value||loading.value||!scope||!summary.value?.can_export)return
  exporting.value=true;exportError.value=''
  try{
    const current=unwrap(await requireBackend().rpc('get_dashboard_summary',{p_village_id:scope.village_id,p_neighborhood_id:scope.neighborhood_id})) as Summary
    if(!current?.can_export||!current.is_demo||current.village_id!==scope.village_id||current.neighborhood_id!==scope.neighborhood_id||selectedScope.value?.key!==scope.key)throw new Error('Kewenangan ekspor atau cakupan wilayah tidak valid.')
    const sections:import('./reportExport').ReportSection[]=[]
    function add(title:string,rows:{label:string;value:string|number|null}[]){sections.push({title,rows})}
    const s=current.services,c=current.complaints,p=current.population,b=current.budget,j=current.projects,u=current.businesses,k=current.satisfaction
    if(p)add('Kependudukan',[{label:'Penduduk aktif',value:p.residents},{label:'Laki-laki',value:p.male},{label:'Perempuan',value:p.female},{label:'Jenis kelamin tidak ditentukan',value:p.unspecified},{label:'Keluarga aktif',value:p.households},{label:'RT aktif',value:p.rt},{label:'RW aktif',value:p.rw}])
    if(s)add('Pelayanan warga',[{label:'Total permohonan',value:s.total},...serviceStatuses.map(([key,label])=>({label,value:s[key]??null})),{label:'Permohonan aktif',value:s.active},{label:'Melewati target SLA',value:s.overdue},{label:'Permohonan yang memenuhi syarat evaluasi SLA',value:s.sla_eligible},{label:'Permohonan selesai sesuai SLA',value:s.sla_met},{label:'Kepatuhan SLA (%)',value:s.sla_percent},{label:'Rata-rata penyelesaian (jam)',value:s.average_completion_hours}])
    if(c)add('Pengaduan masyarakat',[{label:'Total pengaduan',value:c.total},...complaintStatuses.map(([key,label])=>({label,value:c[key]??null})),{label:'Pengaduan aktif',value:c.active},{label:'Pengaduan mendesak aktif',value:c.urgent},{label:'Tingkat penyelesaian (%)',value:c.resolution_percent},{label:'Rata-rata penanganan (jam)',value:c.average_resolution_hours}])
    if(b)add('Anggaran wilayah',[{label:'Tahun anggaran',value:b.year},{label:'Pagu anggaran (Rp)',value:b.allocated},{label:'Realisasi anggaran (Rp)',value:b.realized},{label:'Realisasi anggaran (%)',value:b.realization_percent},{label:'Jumlah program',value:b.programs}])
    if(j)add('Pembangunan',[{label:'Jumlah proyek',value:j.total},{label:'Direncanakan',value:j.planned},{label:'Dalam proses',value:j.in_progress},{label:'Selesai',value:j.completed},{label:'Tertunda',value:j.delayed},{label:'Dibatalkan',value:j.cancelled},{label:'Rata-rata progres (%)',value:j.average_progress}])
    if(u)add('UMKM',[{label:'Usaha dalam cakupan',value:u.total},{label:'Disetujui',value:u.approved},{label:'Terpublikasi',value:u.published},{label:'Dalam review',value:u.in_review}])
    if(k)add('Kepuasan warga',[{label:'Jumlah respons',value:k.responses},{label:'Rata-rata penilaian (skala 1-5)',value:k.average_rating}])
    const engine=await import('./reportExport')
    const input={territory:scope.label,generatedAt:current.generated_at,sections,monthly:current.monthly}
    if(format==='pdf')await engine.exportReportPdf(input)
    else await engine.exportReportExcel(input)
  }catch(e){exportError.value=e instanceof Error?e.message:'Laporan gagal dihasilkan.'}
  finally{exporting.value=false}
}
</script>

<template>
<section class="an-page">
  <header class="an-heading">
    <div><span class="an-eyebrow">PAMULANG DIGITAL / ANALYTICS</span><h1>{{heading}}</h1><p>{{description}}</p></div>
    <button class="an-button secondary" :disabled="loading" @click="scopes.length?loadSummary():initialize()"><RefreshCw :size="17"/> Muat ulang</button>
  </header>
  <div class="an-scope-card">
    <div class="an-scope-info"><ShieldCheck :size="22"/><div><strong>Cakupan data demonstrasi</strong><p>Statistik dibatasi berdasarkan wilayah dan kewenangan akun.</p></div></div>
    <label v-if="scopes.length" class="an-scope-select"><span>Wilayah</span><select v-model="scopeKey" :disabled="loading||exporting" @change="loadSummary"><option v-for="scope in scopes" :key="scope.key" :value="scope.key">{{scope.label}}</option></select></label>
  </div>
  <div v-if="error" class="an-alert" role="alert"><AlertCircle :size="20"/><span>{{error}}</span></div>
  <article v-if="loading" class="an-card an-empty" role="status"><LoaderCircle :size="32" class="an-spin"/><strong>Memuat statistik wilayah</strong><span>Menghitung indikator dari database.</span></article>
  <article v-else-if="error" class="an-card an-empty"><AlertCircle :size="32"/><strong>Statistik belum tersedia</strong><button class="an-button secondary" @click="scopes.length?loadSummary():initialize()">Coba kembali</button></article>
  <article v-else-if="!summary" class="an-card an-empty"><Inbox :size="34"/><strong>Belum ada cakupan statistik</strong><span>Akun ini belum memiliki penugasan wilayah yang sesuai untuk melihat indikator operasional.</span></article>
  <template v-else>
    <div class="an-summary-meta"><span>{{selectedScope?.label}}</span><span>Diperbarui {{timestamp(summary.generated_at)}}</span></div>
    <div class="an-kpi-grid">
      <article v-for="item in kpis" :key="item.label" class="an-card an-kpi"><div class="an-kpi-top"><span>{{item.label}}</span><div class="an-icon"><component :is="item.icon" :size="20"/></div></div><strong :class="{'an-unavailable':item.value==='Tidak tersedia'}">{{item.value}}</strong><small>{{item.detail}}</small></article>
    </div>
    <article v-if="summary.services||summary.complaints" class="an-card an-trend">
      <div class="an-card-heading"><div><h2>Tren aktivitas enam bulan</h2><p>Jumlah permohonan dan pengaduan berdasarkan bulan pengajuan. Bulan berjalan belum lengkap.</p></div><ChartNoAxesCombined :size="22"/></div>
      <VChart v-if="summary.monthly.some(m=>(m.services||0)>0||(m.complaints||0)>0)" class="an-chart an-chart-large" :option="trendOption" autoresize/>
      <div v-else class="an-chart-empty"><ChartNoAxesCombined :size="32"/><strong>Belum ada aktivitas pada periode ini</strong><span>Grafik akan tampil setelah data tersedia.</span></div>
      <details class="an-data-details"><summary>Lihat tabel data grafik</summary><div class="an-table-wrap"><table><thead><tr><th scope="col">Bulan</th><th v-if="summary.services" scope="col">Pelayanan</th><th v-if="summary.complaints" scope="col">Pengaduan</th></tr></thead><tbody><tr v-for="month in summary.monthly" :key="month.month"><td>{{monthLabel(month.month)}}</td><td v-if="summary.services">{{number(month.services)}}</td><td v-if="summary.complaints">{{number(month.complaints)}}</td></tr></tbody></table></div></details>
    </article>
    <div class="an-chart-grid">
      <article v-if="summary.services" class="an-card"><div class="an-card-heading"><div><h2>Status pelayanan</h2><p>Distribusi seluruh permohonan dalam cakupan data.</p></div><FileText :size="21"/></div><VChart v-if="Number(summary.services.total)>0" class="an-chart" :option="serviceOption" autoresize/><div v-else class="an-chart-empty"><Inbox :size="29"/><span>Belum ada permohonan.</span></div><div class="an-distribution"><div v-for="[key,name] in serviceStatuses" :key="key"><span>{{name}}</span><strong>{{number(summary.services[key])}}</strong></div></div></article>
      <article v-if="summary.complaints" class="an-card"><div class="an-card-heading"><div><h2>Status pengaduan</h2><p>Distribusi tahapan penanganan laporan warga.</p></div><MessageSquare :size="21"/></div><VChart v-if="Number(summary.complaints.total)>0" class="an-chart" :option="complaintOption" autoresize/><div v-else class="an-chart-empty"><Inbox :size="29"/><span>Belum ada pengaduan.</span></div><div class="an-distribution"><div v-for="[key,name] in complaintStatuses" :key="key"><span>{{name}}</span><strong>{{number(summary.complaints[key])}}</strong></div></div></article>
      <article v-if="summary.population" class="an-card"><div class="an-card-heading"><div><h2>Komposisi penduduk</h2><p>Penduduk aktif berdasarkan jenis kelamin.</p></div><Users :size="21"/></div><VChart v-if="Number(summary.population.residents)>0" class="an-chart" :option="populationOption" autoresize/><div v-else class="an-chart-empty"><Inbox :size="29"/><span>Belum ada data penduduk aktif.</span></div><div class="an-distribution"><div><span>Laki-laki</span><strong>{{number(summary.population.male)}}</strong></div><div><span>Perempuan</span><strong>{{number(summary.population.female)}}</strong></div><div><span>Tidak ditentukan</span><strong>{{number(summary.population.unspecified)}}</strong></div></div></article>
      <article v-if="summary.budget" class="an-card an-budget"><div class="an-card-heading"><div><h2>Realisasi anggaran</h2><p>Tahun anggaran {{summary.budget.year}} sampai tanggal pembaruan.</p></div><Wallet :size="22"/></div><div class="an-budget-total"><span>Total realisasi</span><strong>{{currency(summary.budget.realized)}}</strong><small>dari pagu {{currency(summary.budget.allocated)}}</small></div><div v-if="summary.budget.realization_percent!==null" class="an-budget-progress"><div><span>Penyerapan anggaran</span><strong>{{percent(summary.budget.realization_percent)}}</strong></div><progress :value="Math.max(0,Math.min(100,Number(summary.budget.realization_percent)))" max="100" aria-label="Persentase realisasi anggaran"></progress></div><div v-else class="an-muted">Persentase belum tersedia karena pagu anggaran nol.</div><div class="an-distribution"><div><span>Program anggaran</span><strong>{{number(summary.budget.programs)}}</strong></div></div></article>
    </div>
    <article v-if="performance.length" class="an-card"><div class="an-card-heading"><div><h2>Indikator kinerja operasional</h2><p>Evaluasi penyelesaian layanan dan perkembangan wilayah.</p></div><Clock :size="21"/></div><div class="an-performance"><div v-for="item in performance" :key="item.label"><span>{{item.label}}</span><strong>{{item.value}}</strong></div></div><p class="an-footnote">SLA dihitung dari permohonan selesai yang memiliki target waktu dan tanggal penyelesaian. Rata-rata waktu dihitung dalam jam kalender. Indikator tanpa observasi yang memenuhi syarat ditampilkan sebagai Tidak tersedia.</p></article>
    <div v-if="!isCommunity" class="an-quick-grid">
      <RouterLink v-if="!isExecutive&&auth.hasPermission('services.read')" to="/admin/layanan" class="an-card an-quick"><FileText :size="23"/><div><strong>Kelola pelayanan</strong><small>Pemeriksaan permohonan warga</small></div><ArrowUpRight :size="18"/></RouterLink>
      <RouterLink v-if="!isExecutive&&auth.hasPermission('complaints.read')" to="/admin/pengaduan" class="an-card an-quick"><MessageSquare :size="23"/><div><strong>Kelola pengaduan</strong><small>Monitoring tindak lanjut</small></div><ArrowUpRight :size="18"/></RouterLink>
      <RouterLink v-if="!isExecutive&&auth.hasPermission('population.read')" to="/admin/penduduk" class="an-card an-quick"><Users :size="23"/><div><strong>Data penduduk</strong><small>Administrasi wilayah</small></div><ArrowUpRight :size="18"/></RouterLink>
      <RouterLink v-if="!isExecutive&&auth.hasPermission('reports.read')&&!isReport" to="/admin/laporan" class="an-card an-quick"><Download :size="23"/><div><strong>Laporan wilayah</strong><small>Ringkasan statistik terotorisasi</small></div><ArrowUpRight :size="18"/></RouterLink>
    </div>
    <article v-if="summary.can_export" class="an-card"><div class="an-report-actions"><div class="an-card-heading"><div><h2>Unduh laporan wilayah</h2><p>Ekspor seluruh indikator agregat yang diizinkan pada wilayah terpilih.</p></div></div><div class="an-report-buttons"><button class="an-button secondary" :disabled="exporting||loading" @click="exportReport('xlsx')"><Download :size="17"/> Excel (.xlsx)</button><button class="an-button primary" :disabled="exporting||loading" @click="exportReport('pdf')"><Download :size="17"/> PDF (.pdf)</button></div></div><p v-if="exporting" class="an-footnote" role="status">Memeriksa kewenangan dan menyiapkan laporan...</p><div v-if="exportError" class="an-alert" role="alert"><AlertCircle :size="18"/>{{exportError}}</div></article>
    <footer class="an-footnote">Seluruh angka merupakan data demonstrasi dari database, bukan statistik resmi Kecamatan Pamulang. Cakupan indikator mengikuti kewenangan akun dan status publikasi data.</footer>
  </template>
</section>
</template>

<style scoped>
.an-page{display:grid;gap:22px;min-width:0;color:var(--text,#1d1d1f)}.an-heading,.an-card-heading,.an-summary-meta{display:flex;align-items:center;justify-content:space-between;gap:16px;flex-wrap:wrap}.an-heading h1{font-size:clamp(28px,3.2vw,40px);line-height:1.15;letter-spacing:-.045em;font-weight:700;margin:8px 0}.an-eyebrow{font-size:10px;letter-spacing:.13em;font-weight:700;color:var(--primary,#047857)}.an-heading p,.an-card-heading p{font-size:13px;line-height:1.65;color:var(--muted,#68686d);margin:6px 0}.an-heading>div,.an-card-heading>div{min-width:0}.an-card-heading>svg{color:var(--muted,#68686d);flex-shrink:0}.an-card-heading h2{font-size:19px;line-height:1.3;letter-spacing:-.025em;font-weight:650;margin:0}.an-card,.an-scope-card{min-width:0;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:18px;padding:22px}.an-button{display:inline-flex;align-items:center;justify-content:center;gap:9px;min-height:44px;padding:11px 16px;border:1px solid transparent;border-radius:11px;font:inherit;font-weight:600;font-size:12px;cursor:pointer;transition:background .15s,border-color .15s}.an-button.secondary{border-color:var(--border,#e5e5ea);background:var(--surface,#fff);color:var(--text,#1d1d1f)}.an-button.secondary:hover{background:var(--bg,#f5f5f7)}.an-button.primary{background:#047857;color:#fff}.an-button.primary:hover{background:#065f46}.an-button:disabled{opacity:.5;cursor:not-allowed}.an-scope-card{display:flex;align-items:center;justify-content:space-between;gap:18px;flex-wrap:wrap;padding:18px 22px}.an-scope-info{display:flex;align-items:flex-start;gap:13px;flex:1;min-width:min(240px,100%)}.an-scope-info>svg{flex-shrink:0;color:var(--primary,#047857);margin-top:1px}.an-scope-info strong{font-size:13px;font-weight:650}.an-scope-info p{font-size:12px;line-height:1.6;color:var(--muted,#68686d);margin:5px 0 0}.an-scope-select{display:flex;align-items:center;gap:10px;font-size:12px;min-width:0}.an-scope-select>span{font-weight:600;color:var(--muted,#68686d)}.an-scope-select select{background:var(--bg,#f5f5f7);border:1px solid var(--border,#e5e5ea);border-radius:10px;padding:12px;color:inherit;font:inherit;max-width:300px;min-height:44px}.an-summary-meta{font-size:11px;color:var(--muted,#68686d);font-weight:500}.an-summary-meta span:first-child{font-weight:650;color:var(--text,#1d1d1f)}.an-kpi-grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:15px}.an-kpi{display:flex;flex-direction:column;gap:12px;min-height:151px}.an-kpi-top{display:flex;align-items:center;justify-content:space-between;gap:10px}.an-kpi-top>span{font-size:12px;font-weight:600;line-height:1.45;color:var(--muted,#68686d)}.an-icon{display:grid;place-items:center;width:40px;height:40px;flex-shrink:0;background:var(--soft,#ecfdf5);color:var(--primary,#047857);border-radius:12px}.an-kpi>strong{font-size:clamp(26px,3vw,35px);font-weight:700;letter-spacing:-.04em;line-height:1.2;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}.an-kpi>strong.an-unavailable{font-size:18px;letter-spacing:-.015em;color:var(--muted,#68686d)}.an-kpi>small{font-size:11px;line-height:1.6;color:var(--muted,#68686d);margin-top:auto;overflow-wrap:anywhere}.an-chart-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px}.an-chart{width:100%;height:255px;margin:12px 0;min-width:0}.an-chart-large{height:315px}.an-chart-empty{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;text-align:center;min-height:220px;padding:20px;font-size:12px;line-height:1.55;color:var(--muted,#68686d)}.an-chart-empty strong{font-size:14px;font-weight:600;color:var(--text,#1d1d1f)}.an-trend .an-chart-empty{min-height:280px}.an-distribution,.an-performance{display:grid;gap:0}.an-distribution>div,.an-performance>div{display:flex;justify-content:space-between;align-items:center;gap:15px;padding:12px 0;border-bottom:1px solid var(--border,#e5e5ea);font-size:12px;line-height:1.55}.an-distribution>div:last-child,.an-performance>div:last-child{border-bottom:0}.an-distribution span,.an-performance span{color:var(--muted,#68686d)}.an-distribution strong,.an-performance strong{text-align:right;font-weight:650;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}.an-performance{margin-top:14px}.an-performance>div{padding:16px 0;font-size:13px}.an-data-details{margin-top:14px;border-top:1px solid var(--border,#e5e5ea);padding-top:16px;font-size:12px}.an-data-details summary{cursor:pointer;font-weight:600;color:var(--primary,#047857)}.an-table-wrap{overflow:auto;margin-top:14px}.an-table-wrap table{width:100%;min-width:270px;border-collapse:collapse;font-size:12px}.an-table-wrap th,.an-table-wrap td{text-align:left;padding:12px 10px;border-bottom:1px solid var(--border,#e5e5ea)}.an-table-wrap th{background:var(--bg,#f5f5f7);font-weight:650;color:var(--muted,#68686d)}.an-table-wrap tr:last-child td{border-bottom:0}.an-budget-total{display:grid;gap:10px;padding:26px 0 22px}.an-budget-total>span,.an-budget-total>small{font-size:12px;color:var(--muted,#68686d)}.an-budget-total>strong{font-size:clamp(21px,2.6vw,33px);line-height:1.25;letter-spacing:-.035em;font-weight:700;overflow-wrap:anywhere}.an-budget-progress{display:grid;gap:12px;padding:14px 0 22px}.an-budget-progress>div{display:flex;justify-content:space-between;gap:12px;font-size:12px}.an-budget-progress progress{display:block;width:100%;height:11px;border:0;border-radius:6px;accent-color:#047857;overflow:hidden}.an-budget-progress progress::-webkit-progress-bar{background:var(--border,#e5e5ea)}.an-budget-progress progress::-webkit-progress-value{background:#047857;border-radius:6px}.an-muted,.an-footnote{font-size:11px;color:var(--muted,#68686d);line-height:1.75}.an-footnote{margin:16px 0 0}.an-quick-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px}.an-quick{display:flex;align-items:center;gap:15px;color:inherit;text-decoration:none;min-height:84px;transition:background .15s,border-color .15s}.an-quick:hover{border-color:#059669;background:var(--soft,#ecfdf5)}.an-quick>svg:first-child{color:var(--primary,#047857);flex-shrink:0}.an-quick>svg:last-child{margin-left:auto;color:var(--muted,#68686d);flex-shrink:0}.an-quick>div{display:grid;gap:6px;min-width:0}.an-quick strong{font-size:13px;font-weight:650}.an-quick small{font-size:11px;color:var(--muted,#68686d);line-height:1.5}.an-empty{display:grid;justify-items:center;gap:12px;text-align:center;padding:64px 24px;font-size:13px;line-height:1.6;color:var(--muted,#68686d)}.an-empty strong{font-size:17px;color:var(--text,#1d1d1f)}.an-alert{display:flex;align-items:flex-start;gap:12px;padding:15px 17px;border-radius:12px;background:#fee2e2;color:#991b1b;font-size:13px;line-height:1.6;overflow-wrap:anywhere}.an-alert svg{flex-shrink:0}.an-spin{animation:an-rotate 1s linear infinite}@keyframes an-rotate{to{transform:rotate(360deg)}}.an-report-actions{display:flex;align-items:center;justify-content:space-between;gap:15px;flex-wrap:wrap}.an-report-buttons{display:flex;gap:10px;flex-wrap:wrap}.an-page :is(button,a,select,summary):focus-visible{outline:2px solid #059669;outline-offset:3px}@media(min-width:1500px){.an-kpi-grid{grid-template-columns:repeat(4,minmax(0,1fr))}}@media(max-width:1050px){.an-kpi-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:760px){.an-page{gap:16px}.an-card,.an-scope-card{padding:16px;border-radius:15px}.an-heading{align-items:flex-start}.an-heading>.an-button{width:100%}.an-scope-select{width:100%;justify-content:space-between}.an-scope-select select{max-width:75%;flex:1}.an-kpi-grid{gap:10px}.an-kpi{min-height:143px;gap:10px}.an-kpi-top{align-items:flex-start}.an-icon{width:32px;height:32px;border-radius:10px}.an-icon svg{width:17px;height:17px}.an-kpi-top>span{font-size:11px}.an-kpi>strong{font-size:26px}.an-kpi>strong.an-unavailable{font-size:15px}.an-chart-grid,.an-quick-grid{grid-template-columns:1fr;gap:12px}.an-chart-large{height:265px}.an-chart{height:240px}.an-performance>div{align-items:flex-start;font-size:12px}.an-performance strong{max-width:48%}.an-report-buttons{width:100%}.an-report-buttons>.an-button{flex:1}}@media(max-width:360px){.an-kpi-grid{grid-template-columns:1fr}.an-kpi{min-height:126px}.an-heading h1{font-size:26px}.an-scope-select{align-items:flex-start;flex-direction:column}.an-scope-select select{width:100%;max-width:100%}}@media(prefers-reduced-motion:reduce){.an-spin{animation:none}.an-button,.an-quick{transition:none}}
</style>
