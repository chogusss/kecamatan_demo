<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Plus, Pencil, RefreshCw, MapPin, AlertCircle, Search, Building2 } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'
type Village={id:string;name:string}
type Neighborhood={id:string;village_id:string;kind:'rt'|'rw';code:string;name:string;parent_id:string|null;active:boolean}
const auth=useAuthStore()
const villages=ref<Village[]>([]),rows=ref<Neighborhood[]>([]),villageId=ref(''),query=ref(''),filter=ref('all'),loading=ref(false),saving=ref(false),error=ref(''),success=ref(''),editor=ref(false),editingId=ref<string|null>(null)
const kind=ref<'rt'|'rw'>('rw'),code=ref(''),name=ref(''),parentId=ref(''),active=ref(true),confirmed=ref(false)
let sequence=0
const allowed=computed(()=>auth.effectiveAssignments.filter(a=>a.permissions.includes('neighborhoods.manage')&&a.village_id&&!a.neighborhood_id).map(a=>a.village_id as string))
const rwOptions=computed(()=>rows.value.filter(r=>r.kind==='rw'&&(r.active||r.id===parentId.value)))
const visible=computed(()=>rows.value.filter(r=>(filter.value==='all'||(filter.value==='inactive'?!r.active:r.kind===filter.value))&&`${r.code} ${r.name}`.toLowerCase().includes(query.value.trim().toLowerCase())))
const rwCount=computed(()=>rows.value.filter(r=>r.kind==='rw'&&r.active).length)
const rtCount=computed(()=>rows.value.filter(r=>r.kind==='rt'&&r.active).length)
const inactiveCount=computed(()=>rows.value.filter(r=>!r.active).length)
function parentName(id:string|null){return rows.value.find(r=>r.id===id)?.name||'-'}
async function initialize(){
 try{
  if(!allowed.value.length)throw new Error('Tidak ada wilayah yang diotorisasi.')
  const result=await requireBackend().from('villages').select('id,name').eq('active',true).eq('is_demo',true).in('id',allowed.value).order('name')
  if(result.error)throw new Error('Daftar wilayah tidak dapat dimuat.')
  villages.value=result.data||[]
  if(!villages.value.some(v=>v.id===villageId.value))villageId.value=villages.value[0]?.id||''
 }catch(e){error.value=e instanceof Error?e.message:'Wilayah tidak tersedia.'}
}
async function load(){
 const seq=++sequence;rows.value=[];error.value='';success.value='';editor.value=false
 if(!villageId.value||!allowed.value.includes(villageId.value))return
 loading.value=true
 try{
  const list:Neighborhood[]=[]
  for(let offset=0;;offset+=500){
   const result=await requireBackend().from('neighborhoods').select('id,village_id,kind,code,name,parent_id,active').eq('village_id',villageId.value).order('kind',{ascending:false}).order('code').order('id').range(offset,offset+499)
   if(seq!==sequence)return
   if(result.error)throw new Error('Data RT/RW tidak dapat dimuat.')
   const batch=(result.data||[]) as Neighborhood[];list.push(...batch);if(batch.length<500)break
  }
  rows.value=list
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Data tidak tersedia.'}
 finally{if(seq===sequence)loading.value=false}
}
function open(row?:Neighborhood){editingId.value=row?.id||null;kind.value=row?.kind||'rw';code.value=row?.code||'';name.value=row?.name||'';parentId.value=row?.parent_id||'';active.value=row?.active??true;confirmed.value=false;editor.value=true;error.value='';success.value=''}
async function save(){
 if(saving.value||!confirmed.value||!allowed.value.includes(villageId.value))return
 error.value='';success.value=''
 if(!/^[A-Z0-9][A-Z0-9-]{0,29}$/.test(code.value.trim().toUpperCase())||name.value.trim().length<2||(kind.value==='rt'&&!parentId.value)){error.value='Periksa kode, nama, dan RW induk.';return}
 saving.value=true
 try{
  const result=await requireBackend().rpc('save_neighborhood',{p_id:editingId.value,p_village_id:villageId.value,p_kind:kind.value,p_code:code.value,p_name:name.value,p_parent_id:kind.value==='rt'?parentId.value:null,p_active:active.value})
  if(result.error){if(result.error.code==='23505')throw new Error('Kode RT/RW sudah digunakan pada wilayah ini.');throw new Error('Perubahan ditolak. Periksa relasi wilayah, keluarga aktif, keanggotaan, dan penugasan role.')}
  editor.value=false;await load();if(!error.value)success.value='Struktur wilayah berhasil disimpan.'
 }catch(e){error.value=e instanceof Error?e.message:'Penyimpanan gagal.'}
 finally{saving.value=false}
}
watch(allowed,()=>void initialize(),{immediate:true})
watch(villageId,()=>void load())
</script>
<template>
<div class="nm-root">
 <header class="nm-heading"><div><span class="nm-tag">ADMINISTRASI WILAYAH</span><h1>Manajemen RT dan RW</h1><p>Atur struktur lingkungan pada wilayah simulasi yang diotorisasi.</p></div><button type="button" class="nm-button primary" :disabled="loading||saving||!villageId" @click="open()"><Plus :size="18"/> Tambah RT/RW</button></header>
 <div class="nm-info">DATA SINTETIS | Pemindahan struktur wilayah dan penghapusan permanen tidak tersedia.</div>
 <div v-if="error" class="nm-alert" role="alert"><AlertCircle :size="18"/>{{error}}</div><div v-if="success" class="nm-success" role="status">{{success}}</div>
 <div class="nm-toolbar"><select v-model="villageId" aria-label="Wilayah" :disabled="saving"><option v-for="v in villages" :key="v.id" :value="v.id">{{v.name}}</option></select><div class="nm-search"><Search :size="17"/><input v-model="query" placeholder="Cari kode atau nama RT/RW" aria-label="Cari lingkungan"/></div><select v-model="filter" aria-label="Filter lingkungan"><option value="all">Semua lingkungan</option><option value="rw">RW</option><option value="rt">RT</option><option value="inactive">Nonaktif</option></select><button type="button" class="nm-button" :disabled="loading||saving" @click="load"><RefreshCw :size="16"/> Muat ulang</button></div>
 <div class="nm-metrics"><article><Building2 :size="23"/><small>RW aktif</small><strong>{{rwCount}}</strong></article><article><MapPin :size="23"/><small>RT aktif</small><strong>{{rtCount}}</strong></article><article><small>Lingkungan nonaktif</small><strong>{{inactiveCount}}</strong></article></div>
 <form v-if="editor" class="nm-panel nm-form" @submit.prevent="save"><h2>{{editingId?'Edit lingkungan':'Tambah lingkungan baru'}}</h2><label>Jenis lingkungan<select v-model="kind" :disabled="!!editingId||saving"><option value="rw">Rukun Warga (RW)</option><option value="rt">Rukun Tetangga (RT)</option></select></label><label v-if="kind==='rt'">RW induk<select v-model="parentId" required :disabled="!!editingId||saving"><option value="" disabled>Pilih RW induk</option><option v-for="rw in rwOptions" :key="rw.id" :value="rw.id">{{rw.name}} ({{rw.code}})</option></select></label><label>Kode lingkungan<input v-model="code" required maxlength="30" placeholder="001" :disabled="saving"/></label><label>Nama lingkungan<input v-model="name" required minlength="2" maxlength="120" placeholder="RW Simulasi 001" :disabled="saving"/></label><label class="nm-check"><input type="checkbox" v-model="active" :disabled="saving"/> Lingkungan aktif</label><label class="nm-check"><input type="checkbox" v-model="confirmed" required :disabled="saving"/> Saya memastikan perubahan ini hanya menggunakan data sintetis.</label><div class="nm-actions"><button type="button" class="nm-button" :disabled="saving" @click="editor=false">Batal</button><button type="submit" class="nm-button primary" :disabled="saving||!confirmed">{{saving?'Menyimpan...':'Simpan lingkungan'}}</button></div></form>
 <section class="nm-panel"><h2>Daftar lingkungan</h2><p v-if="loading" role="status">Memuat struktur wilayah...</p><p v-else-if="!visible.length">Belum ada lingkungan yang sesuai.</p><div v-else class="nm-table" tabindex="0" aria-label="Daftar lingkungan"><table><thead><tr><th scope="col">Kode</th><th scope="col">Nama lingkungan</th><th scope="col">Jenis</th><th scope="col">RW induk</th><th scope="col">Status</th><th scope="col">Tindakan</th></tr></thead><tbody><tr v-for="row in visible" :key="row.id"><td>{{row.code}}</td><td>{{row.name}}</td><td>{{row.kind.toUpperCase()}}</td><td>{{parentName(row.parent_id)}}</td><td><span :class="['nm-status',{inactive:!row.active}]">{{row.active?'Aktif':'Nonaktif'}}</span></td><td><button type="button" class="nm-button" :disabled="saving" @click="open(row)"><Pencil :size="14"/> Edit</button></td></tr></tbody></table></div></section>
</div>
</template>
<style scoped>
.nm-root{display:grid;gap:20px;min-width:0}.nm-heading,.nm-toolbar,.nm-actions{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}.nm-heading h1{font-size:clamp(25px,3vw,35px);letter-spacing:-.04em;margin:6px 0}.nm-heading p,.nm-panel p{color:var(--muted,#68686d);font-size:13px;line-height:1.6}.nm-tag{font-size:11px;font-weight:700;letter-spacing:.1em;color:#047857}.nm-info,.nm-alert,.nm-success{padding:14px 17px;border-radius:12px;font-size:12px;line-height:1.6;background:var(--soft,#ecfdf5);color:var(--text,#1d1d1f)}.nm-alert{display:flex;align-items:center;gap:10px;background:#fee2e2;color:#991b1b}.nm-success{background:#d1fae5;color:#065f46}.nm-button{min-height:44px;border:1px solid var(--border,#e5e5ea);border-radius:10px;padding:10px 14px;background:var(--surface,#fff);color:inherit;display:inline-flex;align-items:center;justify-content:center;gap:7px;font:inherit;font-size:13px;font-weight:600;cursor:pointer}.nm-button.primary{background:#047857;color:white;border-color:#047857}.nm-button:disabled{opacity:.5;cursor:not-allowed}.nm-root input:not([type=checkbox]),.nm-root select{min-height:44px;border:1px solid var(--border,#e5e5ea);border-radius:10px;background:var(--surface,#fff);color:inherit;padding:10px 12px;font:inherit;font-size:13px;max-width:100%;box-sizing:border-box}.nm-search{display:flex;align-items:center;gap:8px;flex:1;min-width:min(220px,100%)}.nm-search input{width:100%;min-width:0}.nm-metrics{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}.nm-metrics article,.nm-panel{border:1px solid var(--border,#e5e5ea);border-radius:16px;background:var(--surface,#fff);padding:22px;min-width:0}.nm-metrics article{display:grid;gap:10px;align-content:start}.nm-metrics svg{color:#047857}.nm-metrics small{color:var(--muted,#68686d);font-size:12px}.nm-metrics strong{font-size:32px;letter-spacing:-.04em}.nm-panel h2{font-size:18px;margin:0 0 15px}.nm-form{display:grid;gap:15px}.nm-form label{display:grid;gap:8px;font-size:13px;font-weight:600}.nm-form .nm-check{display:flex;align-items:center;font-weight:400}.nm-check input{accent-color:#047857;width:18px;height:18px}.nm-actions{justify-content:flex-end}.nm-table{overflow:auto}.nm-table table{width:100%;min-width:640px;border-collapse:collapse;text-align:left;font-size:13px}.nm-table th,.nm-table td{padding:13px 11px;border-bottom:1px solid var(--border,#e5e5ea)}.nm-table th{background:var(--bg,#f5f5f7)}.nm-status{display:inline-block;padding:5px 10px;background:#d1fae5;color:#065f46;border-radius:20px;font-size:12px}.nm-status.inactive{background:#e5e7eb;color:#374151}.nm-root :is(input,select,button,[tabindex]):focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:650px){.nm-metrics{grid-template-columns:1fr}.nm-panel,.nm-metrics article{padding:16px}.nm-toolbar>*{flex:1}.nm-heading>.nm-button{width:100%}}
</style>
