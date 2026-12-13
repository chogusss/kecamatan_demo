<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Plus, Pencil, Save, X, RefreshCw, FileText, AlertCircle, LoaderCircle, ShieldCheck } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'
const auth=useAuthStore()
const props=defineProps<{serviceId:string;villageId:string}>()
type Requirement={id:string;name:string;description:string;required:boolean;sort_order:number}
const rows=ref<Requirement[]>([]),loading=ref(false),saving=ref(false),error=ref(''),success=ref('')
const editing=ref(false),editId=ref<string|null>(null),confirmed=ref(false)
const form=ref({name:'',description:'',required:false,sort_order:0})
let sequence=0
const canManage=computed(()=>auth.authorized&&auth.effectiveAssignments.some(a=>a.permissions.includes('services.manage')&&(a.role==='super_admin'||(a.village_id===props.villageId&&!a.neighborhood_id))))
async function load(){
 const seq=++sequence;loading.value=true;error.value='';rows.value=[]
 try{
  if(!canManage.value)throw new Error('Akses pengelolaan persyaratan tidak tersedia.')
  const db=requireBackend()
  const service=await db.from('service_types').select('id').eq('id',props.serviceId).eq('village_id',props.villageId).eq('is_demo',true).single()
  if(service.error||!service.data)throw new Error('Jenis pelayanan tidak tersedia.')
  const result=await db.from('service_requirements').select('id,name,description,required,sort_order').eq('service_type_id',props.serviceId).order('sort_order').order('created_at')
  if(result.error)throw new Error('Persyaratan gagal dimuat.')
  if(seq===sequence)rows.value=result.data||[]
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Data gagal dimuat.'}
 finally{if(seq===sequence)loading.value=false}
}
function open(row?:Requirement){
 if(!canManage.value||saving.value)return
 editId.value=row?.id||null;form.value=row?{name:row.name,description:row.description,required:row.required,sort_order:row.sort_order}:{name:'',description:'',required:false,sort_order:Math.max(0,...rows.value.map(r=>r.sort_order))+1};editing.value=true;confirmed.value=false;success.value='';error.value=''
}
function close(){editing.value=false;editId.value=null;confirmed.value=false}
async function save(){
 if(saving.value||!canManage.value||!confirmed.value)return
 const serviceId=props.serviceId,seq=sequence
 const data={name:form.value.name.trim(),description:form.value.description.trim(),required:form.value.required,sort_order:Number(form.value.sort_order)}
 if(!data.name||data.name.length>160||data.description.length>2000||!Number.isInteger(data.sort_order)||data.sort_order<0||data.sort_order>2147483647){error.value='Periksa kelengkapan dan urutan persyaratan.';return}
 saving.value=true;error.value='';success.value=''
 try{
  const db=requireBackend()
  const service=await db.from('service_types').select('id,active').eq('id',serviceId).eq('village_id',props.villageId).single()
  if(service.error||!service.data)throw new Error('Jenis pelayanan tidak tersedia.')
  if(service.data.active)throw new Error('Nonaktifkan pelayanan sebelum mengubah persyaratan.')
  if(seq!==sequence||serviceId!==props.serviceId)return
  const result=editId.value?await db.from('service_requirements').update(data).eq('id',editId.value).eq('service_type_id',serviceId).select('id').single():await db.from('service_requirements').insert({...data,service_type_id:serviceId}).select('id').single()
  if(result.error)throw new Error('Persyaratan gagal disimpan. Periksa hak akses dan data.')
  if(seq===sequence){close();await load();if(!error.value)success.value='Persyaratan berhasil disimpan.'}
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Operasi gagal.'}
 finally{saving.value=false}
}
watch(()=>[props.serviceId,props.villageId],()=>{close();success.value='';void load()},{immediate:true})
</script>
<template>
 <section class="sr-panel" aria-labelledby="sr-title">
  <header class="sr-header"><div><h3 id="sr-title">Persyaratan dokumen</h3><p>Atur dokumen yang diperlukan untuk pelayanan simulasi.</p></div><div class="sr-actions"><button type="button" :disabled="loading||saving" @click="load" aria-label="Muat ulang persyaratan"><RefreshCw :size="16"/></button><button v-if="canManage" type="button" class="primary" :disabled="loading||saving" @click="open()"><Plus :size="17"/> Tambah persyaratan</button></div></header>
  <div class="sr-notice"><ShieldCheck :size="18"/><span>Nonaktifkan jenis pelayanan sebelum mengubah persyaratan. Dokumen wajib memerlukan sistem pemeriksaan lampiran yang berfungsi sebelum permohonan dapat diverifikasi.</span></div>
  <div v-if="error" class="sr-error" role="alert"><AlertCircle :size="18"/>{{error}}</div><p v-if="success" class="sr-success" role="status">{{success}}</p>
  <p v-if="loading" class="sr-empty" role="status"><LoaderCircle :size="19"/> Memuat persyaratan...</p>
  <p v-else-if="!rows.length" class="sr-empty">Belum ada persyaratan yang tersedia.</p>
  <div v-else class="sr-list"><article v-for="row in rows" :key="row.id"><FileText :size="19"/><div><strong>{{row.name}}</strong><p>{{row.description||'Tidak ada deskripsi.'}}</p><small>{{row.required?'Wajib':'Opsional'}} | Urutan {{row.sort_order}}</small></div><button v-if="canManage" type="button" :disabled="saving" aria-label="Edit persyaratan" @click="open(row)"><Pencil :size="16"/></button></article></div>
  <form v-if="editing" class="sr-form" @submit.prevent="save"><header class="sr-header"><h4>{{editId?'Edit persyaratan':'Persyaratan baru'}}</h4><button type="button" :disabled="saving" aria-label="Tutup formulir" @click="close"><X :size="18"/></button></header><label>Nama dokumen<input v-model="form.name" maxlength="160" required/></label><label>Deskripsi<textarea v-model="form.description" maxlength="2000" rows="3"/></label><label>Urutan tampilan<input v-model.number="form.sort_order" type="number" min="0" max="2147483647" step="1" required/></label><label class="sr-check"><input v-model="form.required" type="checkbox"/> Dokumen wajib</label><label class="sr-check"><input v-model="confirmed" type="checkbox" required/> Saya memastikan persyaratan ini hanya untuk demonstrasi.</label><div class="sr-actions"><button type="button" :disabled="saving" @click="close">Batal</button><button class="primary" type="submit" :disabled="saving||!confirmed"><Save :size="17"/>{{saving?'Menyimpan...':'Simpan'}}</button></div></form>
 </section>
</template>
<style scoped>
.sr-panel{border-top:1px solid var(--border,#e5e5ea);padding-top:22px;margin-top:22px;display:grid;gap:16px}.sr-header,.sr-actions{display:flex;align-items:center;gap:10px;flex-wrap:wrap}.sr-header{justify-content:space-between}.sr-header h3,.sr-header h4{font-size:16px;font-weight:650;margin:0}.sr-header p,.sr-list p{font-size:12px;line-height:1.6;color:var(--muted,#68686d);margin:6px 0}.sr-panel button{display:inline-flex;justify-content:center;align-items:center;gap:8px;min-height:44px;padding:10px 13px;border:1px solid var(--border,#e5e5ea);border-radius:10px;background:var(--surface,#fff);color:inherit;font:inherit;font-size:12px;font-weight:600;cursor:pointer}.sr-panel button.primary{background:#047857;color:#fff;border-color:#047857}.sr-panel button:disabled{opacity:.5;cursor:not-allowed}.sr-notice,.sr-error,.sr-success,.sr-empty{display:flex;align-items:flex-start;gap:9px;padding:13px;border-radius:10px;font-size:12px;line-height:1.65;background:var(--bg,#f5f5f7);color:var(--muted,#68686d);margin:0}.sr-notice svg,.sr-error svg{flex-shrink:0}.sr-error{background:#fee2e2;color:#991b1b}.sr-success{background:#d1fae5;color:#065f46}.sr-list{display:grid;gap:10px}.sr-list article{display:flex;align-items:flex-start;gap:12px;padding:15px;border:1px solid var(--border,#e5e5ea);border-radius:12px}.sr-list article>svg{color:var(--primary,#047857);flex-shrink:0}.sr-list article>div{flex:1;min-width:0;overflow-wrap:anywhere}.sr-list strong{font-size:13px}.sr-list small{font-size:11px;color:var(--muted,#68686d)}.sr-form{display:grid;gap:14px;padding:18px;border:1px solid var(--border,#e5e5ea);border-radius:12px}.sr-form label{display:grid;gap:7px;font-size:12px;font-weight:600}.sr-form input:not([type=checkbox]),.sr-form textarea{width:100%;box-sizing:border-box;min-height:44px;padding:11px;border:1px solid var(--border,#e5e5ea);border-radius:9px;background:var(--bg,#f5f5f7);color:inherit;font:inherit;font-size:14px;font-weight:400}.sr-form .sr-check{display:flex;align-items:flex-start;gap:9px;font-weight:400;line-height:1.6}.sr-check input{accent-color:#047857;width:18px;height:18px;flex-shrink:0}.sr-form .sr-actions{justify-content:flex-end}.sr-panel :is(button,input,textarea):focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:600px){.sr-header .sr-actions{width:100%}.sr-form{padding:12px}.sr-list article{padding:12px}}
</style>
