<script setup lang="ts">
import { computed, ref, watch, onUnmounted } from 'vue'
import { Users, Search, RefreshCw, ShieldCheck, UserRound, KeyRound, Plus, X, ChevronLeft, ChevronRight, AlertCircle, CheckCircle2, LoaderCircle, Inbox } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'

type Assignment={id:string;role_code:string;village_id:string|null;neighborhood_id:string|null;assigned_at:string}
type ManagedUser={id:string;full_name:string;active:boolean;verified_at:string|null;created_at:string;assignments:Assignment[]}
type Village={id:string;name:string}
type Neighborhood={id:string;name:string;kind:string;village_id:string;parent_id:string|null}
const auth=useAuthStore()
const users=ref<ManagedUser[]>([]),villages=ref<Village[]>([]),neighborhoods=ref<Neighborhood[]>([])
const total=ref(0),offset=ref(0),pageSize=25,search=ref(''),scope=ref('')
const loading=ref(false),saving=ref(false),error=ref(''),success=ref('')
const selected=ref<ManagedUser|null>(null),assignmentOpen=ref(false),confirmed=ref(false)
const roleCode=ref(''),assignmentVillage=ref(''),assignmentNeighborhood=ref('')
let sequence=0, searchTimer:ReturnType<typeof setTimeout>|undefined
const roleLabels:Record<string,string>={citizen:'Warga',rt_head:'Ketua RT',rw_head:'Ketua RW',service_officer:'Petugas Pelayanan',village_operator:'Operator Kelurahan',village_admin:'Admin Kelurahan',village_secretary:'Sekretaris Kelurahan',village_head:'Lurah',super_admin:'Super Admin'}
const roles=Object.entries(roleLabels).filter(([code])=>!['citizen','super_admin'].includes(code))
const canManage=computed(()=>auth.authorized&&auth.hasPermission('users.manage'))
const canAssign=computed(()=>auth.authorized&&auth.hasPermission('roles.manage'))
const allowedVillageIds=computed(()=>[...new Set(auth.effectiveAssignments.filter(a=>a.village_id&&!a.neighborhood_id&&a.permissions.includes('users.read')).map(a=>a.village_id))])
const allowedVillages=computed(()=>villages.value.filter(v=>canManage.value||allowedVillageIds.value.includes(v.id)))
const currentPage=computed(()=>Math.floor(offset.value/pageSize)+1)
const totalPages=computed(()=>Math.max(1,Math.ceil(total.value/pageSize)))
const needsNeighborhood=computed(()=>['rt_head','rw_head'].includes(roleCode.value))
const matchingNeighborhoods=computed(()=>neighborhoods.value.filter(n=>n.village_id===assignmentVillage.value&&n.kind===(roleCode.value==='rt_head'?'rt':'rw')))
const protectedAccount=computed(()=>!selected.value||selected.value.id===auth.user?.id||selected.value.assignments.some(a=>a.role_code==='super_admin'))
const label=(code:string)=>roleLabels[code]||code
const villageLabel=(id:string|null)=>id?villages.value.find(v=>v.id===id)?.name||'Wilayah tidak tersedia':'Tanpa cakupan wilayah'
function neighborhoodLabel(id:string|null){if(!id)return '';const n=neighborhoods.value.find(n=>n.id===id);if(!n)return 'Lingkungan tidak tersedia';const p=neighborhoods.value.find(item=>item.id===n.parent_id);return [p?.name,n.name].filter(Boolean).join(' / ')}
function formatDate(value:string|null){return value?new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeZone:'Asia/Jakarta'}).format(new Date(value)):'Belum tersedia'}
function unwrap(result:{data:any;error:any}){if(result.error)throw new Error('Operasi ditolak atau data belum tersedia. Periksa koneksi dan kewenangan akun.');return result.data}
async function initialize(){
 loading.value=true;error.value=''
 try{
  const db=requireBackend()
  villages.value=unwrap(await db.from('villages').select('id,name').eq('active',true).eq('is_demo',true).order('name'))||[]
  if(!canManage.value)scope.value=allowedVillages.value[0]?.id||''
  if(allowedVillages.value.length)neighborhoods.value=unwrap(await db.from('neighborhoods').select('id,name,kind,village_id,parent_id').eq('active',true).in('village_id',allowedVillages.value.map(v=>v.id)).order('code'))||[]
  await load()
 }catch(e){error.value=e instanceof Error?e.message:'Inisialisasi gagal.';loading.value=false}
}
async function load(preserveSelection=false){
 const seq=++sequence, selectedId=preserveSelection?selected.value?.id:null
 loading.value=true;error.value='';success.value='';users.value=[];total.value=0
 if(!preserveSelection)closeDetail()
 try{
  if(!canManage.value&&(!scope.value||!allowedVillageIds.value.includes(scope.value)))throw new Error('Tidak ada cakupan pengelolaan pengguna yang sesuai.')
  const result=unwrap(await requireBackend().rpc('list_managed_users',{p_village_id:scope.value||null,p_search:search.value.trim(),p_limit:pageSize,p_offset:offset.value}))
  if(seq!==sequence)return
  if(!result||!Array.isArray(result.items)||!Number.isFinite(Number(result.total)))throw new Error('Respons daftar pengguna tidak valid.')
  users.value=result.items;total.value=Number(result.total)
  if(offset.value>0&&offset.value>=total.value){offset.value=Math.max(0,Math.floor(Math.max(0,total.value-1)/pageSize)*pageSize);await load();return}
  if(selectedId)selected.value=users.value.find(u=>u.id===selectedId)||null
 }catch(e){if(seq===sequence){error.value=e instanceof Error?e.message:'Daftar pengguna gagal dimuat.';selected.value=null}}
 finally{if(seq===sequence)loading.value=false}
}
function closeAssignment(){assignmentOpen.value=false;roleCode.value='';assignmentVillage.value='';assignmentNeighborhood.value='';confirmed.value=false}
function closeDetail(){selected.value=null;closeAssignment()}
function openDetail(user:ManagedUser){if(saving.value)return;closeAssignment();selected.value=user;error.value='';success.value=''}
function openAssignment(){if(!canAssign.value||protectedAccount.value||!selected.value?.active||saving.value)return;closeAssignment();assignmentOpen.value=true;assignmentVillage.value=scope.value||allowedVillages.value[0]?.id||''}
function changeScope(){offset.value=0;void load()}
function changePage(delta:number){const next=offset.value+delta*pageSize;if(next<0||next>=total.value||saving.value||loading.value)return;offset.value=next;void load()}
async function mutate(operation:()=>Promise<void>,message:string){
 if(saving.value||loading.value)return
 saving.value=true;error.value='';success.value=''
 try{await operation();closeAssignment();await load(true);if(!error.value)success.value=message}
 catch(e){error.value=e instanceof Error?e.message:'Perubahan gagal disimpan.'}
 finally{saving.value=false}
}
async function toggleActive(){
 const user=selected.value
 if(!user||!canManage.value||protectedAccount.value)return
 const next=!user.active
 if(!window.confirm(next?'Aktifkan kembali akun ini?':'Nonaktifkan akun ini? Pengguna tidak dapat mengakses data yang dilindungi setelah status berubah.'))return
 await mutate(async()=>{unwrap(await requireBackend().rpc('set_managed_user_active',{p_user_id:user.id,p_active:next}))},next?'Akun berhasil diaktifkan.':'Akun berhasil dinonaktifkan.')
}
async function assignRole(){
 const user=selected.value
 if(!user||!user.active||protectedAccount.value||!canAssign.value||!confirmed.value)return
 if(!roles.some(([code])=>code===roleCode.value)||!allowedVillages.value.some(v=>v.id===assignmentVillage.value)){error.value='Pilih role dan wilayah yang valid.';return}
 if(needsNeighborhood.value&&!matchingNeighborhoods.value.some(n=>n.id===assignmentNeighborhood.value)){error.value='Pilih lingkungan yang sesuai dengan role.';return}
 const payload={p_user_id:user.id,p_role_code:roleCode.value,p_village_id:assignmentVillage.value,p_neighborhood_id:needsNeighborhood.value?assignmentNeighborhood.value:null}
 await mutate(async()=>{unwrap(await requireBackend().rpc('assign_managed_user_role',payload))},'Penugasan role berhasil disimpan.')
}
async function revokeRole(assignment:Assignment){
 if(!canAssign.value||protectedAccount.value||!selected.value?.assignments.some(a=>a.id===assignment.id)||['citizen','super_admin'].includes(assignment.role_code))return
 if(!window.confirm(`Cabut penugasan ${label(assignment.role_code)} pada ${villageLabel(assignment.village_id)}?`))return
 await mutate(async()=>{unwrap(await requireBackend().rpc('revoke_managed_user_role',{p_assignment_id:assignment.id}))},'Penugasan role berhasil dicabut.')
}
watch(search,()=>{if(searchTimer)clearTimeout(searchTimer);searchTimer=setTimeout(()=>{offset.value=0;void load()},350)})
watch([roleCode,assignmentVillage],()=>{assignmentNeighborhood.value='';confirmed.value=false})
onUnmounted(()=>{sequence++;if(searchTimer)clearTimeout(searchTimer)})
void initialize()
</script>

<template>
<section class="um-page">
  <header class="um-heading"><div><span class="um-eyebrow">PAMULANG DIGITAL / ACCESS MANAGEMENT</span><h1>Manajemen pengguna</h1><p>Kelola akun dan penugasan kewenangan administratif berdasarkan wilayah.</p></div><button class="um-button secondary" :disabled="loading||saving" @click="initialize"><RefreshCw :size="17"/> Muat ulang</button></header>
  <div class="um-notice"><ShieldCheck :size="21"/><div><strong>Kontrol akses terpusat</strong><p>Perubahan status akun dan role memerlukan kewenangan administratif serta sesi MFA terverifikasi. Akun Super Admin dan akun sendiri dilindungi dari perubahan melalui halaman ini.</p></div></div>
  <div v-if="error" class="um-alert danger" role="alert"><AlertCircle :size="19"/>{{error}}</div>
  <div v-if="success" class="um-alert success" role="status"><CheckCircle2 :size="19"/>{{success}}</div>
  <div class="um-metrics"><article class="um-card um-metric"><Users :size="21"/><span>Pengguna dalam cakupan</span><strong>{{loading||error?'--':total.toLocaleString('id-ID')}}</strong><small>Sesuai wilayah dan pencarian aktif</small></article><article class="um-card um-metric"><ShieldCheck :size="21"/><span>Kewenangan akun</span><strong class="um-access">{{canManage?'Administrator sistem':'Akses terbatas'}}</strong><small>{{canAssign?'Dapat mengelola penugasan role':'Pemantauan pengguna'}}</small></article></div>
  <div class="um-toolbar"><label class="um-search"><Search :size="19"/><input v-model="search" maxlength="120" :disabled="saving" placeholder="Cari nama pengguna..." aria-label="Cari nama pengguna"/></label><label class="um-filter"><span>Wilayah</span><select v-model="scope" :disabled="loading||saving" @change="changeScope"><option v-if="canManage" value="">Semua akun</option><option v-if="!canManage&&!allowedVillages.length" value="">Wilayah belum tersedia</option><option v-for="village in allowedVillages" :key="village.id" :value="village.id">{{village.name}}</option></select></label></div>
  <article class="um-card um-table-card">
    <div class="um-card-header"><div><h2>Daftar pengguna</h2><p>Daftar akun terdaftar sesuai cakupan kewenangan.</p></div><Users :size="22"/></div>
    <div v-if="loading" class="um-empty" role="status"><LoaderCircle :size="29" class="um-spin"/><strong>Memuat pengguna</strong></div>
    <div v-else-if="error&&!users.length" class="um-empty"><AlertCircle :size="30"/><strong>Data pengguna tidak tersedia</strong><button class="um-button secondary" @click="initialize">Coba kembali</button></div>
    <div v-else-if="!users.length" class="um-empty"><Inbox :size="32"/><strong>Tidak ada pengguna</strong><span>Belum ada akun yang sesuai dengan pencarian atau wilayah.</span></div>
    <div v-else class="um-table-wrap" tabindex="0" aria-label="Daftar pengguna"><table><thead><tr><th scope="col">Pengguna</th><th scope="col">Role</th><th scope="col">Status akun</th><th scope="col">Verifikasi identitas</th><th scope="col">Terdaftar</th><th scope="col">Tindakan</th></tr></thead><tbody><tr v-for="user in users" :key="user.id"><td><div class="um-user"><span class="um-avatar"><UserRound :size="20"/></span><div><strong>{{user.full_name||'Tanpa nama'}}</strong><small>{{user.id}}</small><small v-if="user.id===auth.user?.id">Akun Anda</small></div></div></td><td><div class="um-role-list"><span v-for="role in [...new Set(user.assignments.map(a=>a.role_code))]" :key="role" class="um-role">{{label(role)}}</span><small v-if="!user.assignments.length">Tidak ada penugasan dalam cakupan</small></div></td><td><span class="um-status" :class="user.active?'active':'inactive'">{{user.active?'Aktif':'Nonaktif'}}</span></td><td>{{user.verified_at?'Terverifikasi':'Belum diverifikasi'}}</td><td>{{formatDate(user.created_at)}}</td><td><button class="um-button secondary" :disabled="saving" @click="openDetail(user)">Detail</button></td></tr></tbody></table></div>
    <div v-if="!loading&&!error" class="um-pagination"><span>{{total.toLocaleString('id-ID')}} pengguna | {{pageSize}} per halaman</span><div class="um-actions"><button class="um-icon-button" aria-label="Halaman sebelumnya" :disabled="offset===0||saving" @click="changePage(-1)"><ChevronLeft :size="19"/></button><span>{{currentPage}} / {{totalPages}}</span><button class="um-icon-button" aria-label="Halaman berikutnya" :disabled="currentPage>=totalPages||saving" @click="changePage(1)"><ChevronRight :size="19"/></button></div></div>
  </article>
  <section v-if="selected" class="um-card um-detail" aria-labelledby="um-detail-heading">
    <div class="um-card-header"><div><h2 id="um-detail-heading">Detail pengguna</h2><p>{{selected.full_name||'Tanpa nama'}}</p></div><button class="um-icon-button" aria-label="Tutup detail" :disabled="saving" @click="closeDetail"><X :size="20"/></button></div>
    <dl class="um-detail-grid"><div><dt>ID pengguna</dt><dd>{{selected.id}}</dd></div><div><dt>Status akun</dt><dd>{{selected.active?'Aktif':'Nonaktif'}}</dd></div><div><dt>Terdaftar</dt><dd>{{formatDate(selected.created_at)}}</dd></div><div><dt>Verifikasi identitas</dt><dd>{{selected.verified_at?formatDate(selected.verified_at):'Belum diverifikasi'}}</dd></div></dl>
    <div v-if="protectedAccount" class="um-notice"><ShieldCheck :size="19"/><span>Akun ini dilindungi dari perubahan status dan penugasan role melalui dashboard.</span></div>
    <div v-else-if="canManage" class="um-actions"><button class="um-button" :class="selected.active?'danger-button':'primary'" :disabled="saving||loading" @click="toggleActive">{{selected.active?'Nonaktifkan akun':'Aktifkan kembali akun'}}</button></div>
    <div class="um-assignment-section"><div class="um-card-header"><div><h3>Penugasan role dan wilayah</h3><p>Setiap penugasan menentukan cakupan akses yang berbeda.</p></div><button v-if="canAssign&&!protectedAccount&&selected.active&&!assignmentOpen" class="um-button primary" :disabled="saving||loading" @click="openAssignment"><Plus :size="17"/> Tambah role</button></div>
      <p v-if="!selected.assignments.length" class="um-empty compact">Belum ada penugasan dalam cakupan akses Anda.</p>
      <div v-else class="um-assignments"><article v-for="assignment in selected.assignments" :key="assignment.id"><KeyRound :size="20"/><div><strong>{{label(assignment.role_code)}}</strong><p>{{villageLabel(assignment.village_id)}}<template v-if="assignment.neighborhood_id"> / {{neighborhoodLabel(assignment.neighborhood_id)}}</template></p><small>Ditugaskan {{formatDate(assignment.assigned_at)}}</small></div><button v-if="canAssign&&!protectedAccount&&!['citizen','super_admin'].includes(assignment.role_code)" class="um-button danger-button" :disabled="saving||loading" @click="revokeRole(assignment)">Cabut role</button></article></div>
    </div>
    <form v-if="assignmentOpen&&canAssign&&!protectedAccount&&selected.active" class="um-form" @submit.prevent="assignRole"><div class="um-card-header"><h3>Penugasan role baru</h3><button type="button" class="um-icon-button" aria-label="Tutup formulir" :disabled="saving" @click="closeAssignment"><X :size="19"/></button></div><label>Role administratif<select v-model="roleCode" required :disabled="saving"><option disabled value="">Pilih role</option><option v-for="[code,name] in roles" :key="code" :value="code">{{name}}</option></select></label><label>Kelurahan simulasi<select v-model="assignmentVillage" required :disabled="saving"><option disabled value="">Pilih kelurahan</option><option v-for="village in allowedVillages" :key="village.id" :value="village.id">{{village.name}}</option></select></label><label v-if="needsNeighborhood">{{roleCode==='rt_head'?'RT':'RW'}}<select v-model="assignmentNeighborhood" required :disabled="saving"><option disabled value="">Pilih lingkungan</option><option v-for="n in matchingNeighborhoods" :key="n.id" :value="n.id">{{neighborhoodLabel(n.id)}}</option></select></label><label class="um-check"><input v-model="confirmed" type="checkbox" required :disabled="saving"/> Saya telah memeriksa role, cakupan wilayah, dan kewenangan pengguna ini untuk lingkungan demonstrasi.</label><div v-if="error" class="um-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div><div class="um-actions"><button class="um-button secondary" type="button" :disabled="saving" @click="closeAssignment">Batal</button><button class="um-button primary" type="submit" :disabled="saving||!confirmed"><LoaderCircle v-if="saving" :size="17" class="um-spin"/><ShieldCheck v-else :size="17"/>{{saving?'Menyimpan...':'Simpan penugasan'}}</button></div></form>
  </section>
  <footer class="um-footnote">Akun baru dibuat melalui registrasi Supabase Auth. Perubahan status dan penugasan administratif dicatat dalam audit trail. Jangan menggunakan identitas warga sebenarnya dalam lingkungan demonstrasi.</footer>
</section>
</template>

<style scoped>
.um-page{display:grid;gap:22px;min-width:0;color:var(--text,#1d1d1f)}.um-heading,.um-card-header,.um-actions,.um-toolbar,.um-pagination{display:flex;align-items:center;gap:12px;flex-wrap:wrap}.um-heading,.um-card-header,.um-pagination{justify-content:space-between}.um-eyebrow{font-size:10px;letter-spacing:.12em;font-weight:700;color:var(--primary,#047857)}.um-heading h1{font-size:clamp(27px,3vw,39px);font-weight:700;letter-spacing:-.045em;line-height:1.15;margin:8px 0}.um-heading p,.um-card-header p,.um-notice p{font-size:13px;line-height:1.65;color:var(--muted,#68686d);margin:6px 0;overflow-wrap:anywhere}.um-heading>div,.um-card-header>div{min-width:0}.um-card-header h2{font-size:18px;font-weight:650;letter-spacing:-.025em;margin:0}.um-card-header h3{font-size:16px;font-weight:650;margin:0}.um-card-header>svg{color:var(--muted,#68686d);flex-shrink:0}.um-card,.um-notice{background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:17px;min-width:0;padding:22px}.um-button,.um-icon-button{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:44px;border:1px solid var(--border,#e5e5ea);border-radius:11px;background:var(--surface,#fff);color:inherit;font:inherit;font-size:12px;font-weight:600;cursor:pointer;padding:10px 15px;line-height:1.45;box-sizing:border-box;transition:background .15s,border-color .15s}.um-icon-button{width:44px;padding:8px;flex-shrink:0}.um-button.primary{background:#047857;color:#fff;border-color:#047857}.um-button.primary:hover{background:#065f46}.um-button.secondary:hover,.um-icon-button:hover{background:var(--bg,#f5f5f7)}.um-button.danger-button{color:#b91c1c;border-color:#fecaca}.um-button.danger-button:hover{background:#fee2e2}.um-button:disabled,.um-icon-button:disabled{opacity:.45;cursor:not-allowed}.um-button svg,.um-icon-button svg{flex-shrink:0}.um-notice,.um-alert{display:flex;align-items:flex-start;gap:12px;font-size:13px;line-height:1.65;overflow-wrap:anywhere}.um-notice{padding:17px 20px}.um-notice>svg{color:var(--primary,#047857);flex-shrink:0;margin-top:2px}.um-notice strong{font-size:13px;font-weight:650}.um-notice p{font-size:12px;margin-bottom:0}.um-alert{padding:14px 16px;border-radius:11px}.um-alert svg{flex-shrink:0}.um-alert.danger{background:#fee2e2;color:#991b1b}.um-alert.success{background:#d1fae5;color:#065f46}.um-metrics{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:16px}.um-metric{display:grid;gap:10px;align-content:start}.um-metric>svg{color:var(--primary,#047857)}.um-metric>span{font-size:12px;font-weight:600;color:var(--muted,#68686d)}.um-metric>strong{font-size:34px;line-height:1.2;font-weight:700;letter-spacing:-.035em;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}.um-metric>strong.um-access{font-size:23px}.um-metric>small{font-size:11px;color:var(--muted,#68686d);line-height:1.5}.um-toolbar{align-items:stretch}.um-search{display:flex;align-items:center;gap:10px;padding:0 14px;min-width:min(220px,100%);flex:1;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:11px}.um-search svg{flex-shrink:0;color:var(--muted,#68686d)}.um-search input{width:100%;min-width:0;min-height:46px;padding:11px 0;border:0;background:transparent;color:inherit;outline:none;font:inherit;font-size:13px}.um-filter{display:flex;align-items:center;gap:12px;min-height:46px;padding:0 13px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:11px;font-size:12px}.um-filter>span{color:var(--muted,#68686d);font-weight:500}.um-filter select{border:0;background:transparent;color:inherit;font:inherit;font-weight:600;max-width:230px;padding:10px 3px}.um-table-card{padding:0;overflow:hidden}.um-table-card>.um-card-header{padding:22px}.um-table-wrap{width:100%;overflow:auto;border-top:1px solid var(--border,#e5e5ea);scrollbar-width:thin}.um-table-wrap table{width:100%;min-width:850px;border-collapse:collapse;text-align:left;font-size:12px}.um-table-wrap th{padding:14px 16px;background:var(--bg,#f5f5f7);color:var(--muted,#68686d);font-weight:650;font-size:11px;white-space:nowrap;border-bottom:1px solid var(--border,#e5e5ea)}.um-table-wrap td{padding:16px;border-bottom:1px solid var(--border,#e5e5ea);vertical-align:middle;line-height:1.5}.um-table-wrap tr:last-child td{border-bottom:0}.um-table-wrap tbody tr:hover{background:var(--bg,#f5f5f7)}.um-user{display:flex;align-items:center;gap:11px;min-width:0}.um-avatar{width:39px;height:39px;display:grid;place-items:center;background:var(--soft,#ecfdf5);color:var(--primary,#047857);border-radius:50%;flex-shrink:0}.um-user>div{display:grid;gap:4px;min-width:0;max-width:220px;overflow-wrap:anywhere}.um-user strong{font-size:13px;font-weight:650}.um-user small,.um-role-list small{font-size:10px;color:var(--muted,#68686d)}.um-role-list{display:flex;gap:5px;flex-wrap:wrap;max-width:240px}.um-role,.um-status{display:inline-flex;align-items:center;padding:5px 9px;border-radius:7px;font-size:11px;font-weight:600;line-height:1.4}.um-role{background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f);border:1px solid var(--border,#e5e5ea)}.um-status.active{background:#d1fae5;color:#065f46}.um-status.inactive{background:#fee2e2;color:#991b1b}.um-pagination{padding:17px 22px;border-top:1px solid var(--border,#e5e5ea);color:var(--muted,#68686d);font-size:12px}.um-empty{display:grid;justify-items:center;gap:11px;text-align:center;padding:58px 20px;color:var(--muted,#68686d);font-size:13px;line-height:1.6}.um-empty strong{font-size:16px;color:var(--text,#1d1d1f)}.um-empty.compact{padding:24px 12px}.um-detail{display:grid;gap:22px;scroll-margin-top:90px}.um-detail-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:20px 24px;margin:0}.um-detail-grid>div{display:grid;align-content:start;gap:7px;min-width:0}.um-detail-grid dt{font-size:11px;font-weight:600;color:var(--muted,#68686d)}.um-detail-grid dd{font-size:13px;line-height:1.65;margin:0;overflow-wrap:anywhere}.um-assignment-section{display:grid;gap:17px;border-top:1px solid var(--border,#e5e5ea);padding-top:22px}.um-assignments{display:grid;gap:10px}.um-assignments article{display:flex;align-items:center;gap:13px;padding:17px;border:1px solid var(--border,#e5e5ea);border-radius:12px}.um-assignments article>svg{color:var(--primary,#047857);flex-shrink:0}.um-assignments article>div{flex:1;min-width:0;overflow-wrap:anywhere}.um-assignments strong{font-size:13px;font-weight:650}.um-assignments p{font-size:12px;color:var(--muted,#68686d);margin:5px 0;line-height:1.5}.um-assignments small{font-size:11px;color:var(--muted,#68686d)}.um-form{display:grid;gap:17px;padding:20px;border:1px solid var(--border,#e5e5ea);background:var(--bg,#f5f5f7);border-radius:14px;max-width:850px}.um-form label{display:grid;gap:8px;font-size:13px;font-weight:600;min-width:0}.um-form select{width:100%;min-width:0;min-height:46px;padding:12px 14px;border:1px solid var(--border,#e5e5ea);border-radius:10px;background:var(--surface,#fff);color:inherit;font:inherit;font-weight:400;box-sizing:border-box}.um-form .um-check{display:flex;align-items:flex-start;gap:10px;font-size:12px;line-height:1.65;font-weight:400;color:var(--muted,#68686d)}.um-check input{width:18px;height:18px;accent-color:#047857;flex-shrink:0;margin-top:3px}.um-form .um-actions{justify-content:flex-end}.um-footnote{font-size:11px;line-height:1.75;color:var(--muted,#68686d)}.um-spin{animation:um-rotate 1s linear infinite}@keyframes um-rotate{to{transform:rotate(360deg)}}.um-page :is(button,a,input,select,[tabindex]):focus-visible,.um-search:focus-within{outline:2px solid #059669;outline-offset:3px}.um-search input:focus-visible{outline:none}@media(max-width:760px){.um-page{gap:16px}.um-card{padding:16px;border-radius:15px}.um-heading>.um-button{width:100%}.um-metrics{gap:10px}.um-metric>strong{font-size:28px}.um-metric>strong.um-access{font-size:18px}.um-table-card{padding:0}.um-table-card>.um-card-header,.um-pagination{padding:16px}.um-search{flex-basis:100%}.um-filter{width:100%;justify-content:space-between}.um-filter select{max-width:75%}.um-detail-grid{grid-template-columns:1fr;gap:15px}.um-assignments article{align-items:flex-start;flex-wrap:wrap;padding:13px}.um-assignments article>.um-button{width:100%}.um-form{padding:14px}.um-form .um-actions>.um-button{flex:1}.um-pagination{justify-content:center}.um-pagination>span{width:100%;text-align:center}.um-empty{padding:36px 16px}}@media(max-width:360px){.um-metrics{grid-template-columns:1fr}.um-heading h1{font-size:25px}}@media(prefers-reduced-motion:reduce){.um-spin{animation:none}.um-button,.um-icon-button{transition:none}}
</style>
