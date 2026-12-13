<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { ListOrdered, CalendarDays, Clock, RefreshCw, AlertCircle, CheckCircle2, LoaderCircle, Ticket, X } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'

const props=defineProps<{requestId:string;villageId:string;requestStatus?:string;readonly?:boolean}>()
const emit=defineEmits<{changed:[]}>()
const auth=useAuthStore()
type Queue={id:string;request_id:string;village_id:string;queue_date:string;queue_number:number;status:string;called_at:string|null;served_at:string|null;cancelled_at:string|null}
type History={id:string;previous_status:string|null;new_status:string;note:string;created_at:string}
const queue=ref<Queue|null>(null),history=ref<History[]>([])
const loading=ref(false),saving=ref(false),error=ref(''),success=ref('')
const date=ref(''),note=ref(''),confirmed=ref(false),showCancel=ref(false)
let sequence=0
const labels:Record<string,string>={waiting:'Menunggu',called:'Dipanggil',served:'Dilayani',cancelled:'Dibatalkan'}
function today(){return new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date())}
function maxDate(){const d=new Date(today()+'T00:00:00+07:00');d.setUTCDate(d.getUTCDate()+30);return new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).format(d)}
function formatDate(value:string){return new Intl.DateTimeFormat('id-ID',{dateStyle:'long',timeZone:'Asia/Jakarta'}).format(new Date(value+'T00:00:00+07:00'))}
function formatTime(value:string){return new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeStyle:'short',timeZone:'Asia/Jakarta'}).format(new Date(value))+' WIB'}
const canManage=computed(()=>!props.readonly&&auth.authorized&&auth.effectiveAssignments.some(a=>a.permissions.includes('services.verify')&&a.village_id===props.villageId&&!a.neighborhood_id))
const canCreate=computed(()=>canManage.value&&!queue.value&&['submitted','in_review','verified','approved'].includes(props.requestStatus||''))
const canCall=computed(()=>canManage.value&&queue.value?.status==='waiting'&&queue.value.queue_date===today()&&['submitted','in_review','verified','approved'].includes(props.requestStatus||''))
const canServe=computed(()=>canManage.value&&queue.value?.status==='called'&&queue.value.queue_date===today())
const canCancel=computed(()=>canManage.value&&!!queue.value&&['waiting','called'].includes(queue.value.status))
const ticketNumber=computed(()=>queue.value?String(queue.value.queue_number).padStart(3,'0'):'')

async function load(){
 const seq=++sequence;loading.value=true;error.value='';queue.value=null;history.value=[]
 try{
  const db=requireBackend()
  const result=await db.from('queues').select('id,request_id,village_id,queue_date,queue_number,status,called_at,served_at,cancelled_at').eq('request_id',props.requestId).eq('village_id',props.villageId).maybeSingle()
  if(result.error)throw new Error('Antrean gagal dimuat. Periksa koneksi dan hak akses.')
  if(seq!==sequence)return
  queue.value=result.data
  if(result.data){
   const events=await db.from('queue_history').select('id,previous_status,new_status,note,created_at').eq('queue_id',result.data.id).order('created_at',{ascending:false}).limit(50)
   if(events.error)throw new Error('Riwayat antrean gagal dimuat.')
   if(seq===sequence)history.value=events.data||[]
  }
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Antrean tidak tersedia.'}
 finally{if(seq===sequence)loading.value=false}
}
async function createQueue(){
 if(saving.value||loading.value||!canCreate.value||!confirmed.value)return
 if(date.value<today()||date.value>maxDate()){error.value='Pilih tanggal dalam 30 hari ke depan.';return}
 const seq=sequence;saving.value=true;error.value='';success.value=''
 try{
  const result=await requireBackend().rpc('create_service_queue',{p_request_id:props.requestId,p_queue_date:date.value})
  if(result.error)throw new Error('Pendaftaran antrean gagal. Permohonan mungkin sudah memiliki antrean atau tidak memenuhi syarat.')
  if(seq===sequence){confirmed.value=false;await load();if(!error.value)success.value='Nomor antrean berhasil diterbitkan.';emit('changed')}
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Pendaftaran gagal.'}
 finally{saving.value=false}
}
async function transition(status:'called'|'served'|'cancelled'){
 const current=queue.value
 if(!current||saving.value||loading.value||!canManage.value)return
 if((status==='called'&&!canCall.value)||(status==='served'&&!canServe.value)||(status==='cancelled'&&!canCancel.value))return
 if(status==='cancelled'&&!note.value.trim()){error.value='Isi alasan pembatalan antrean.';return}
 const seq=sequence;saving.value=true;error.value='';success.value=''
 try{
  const result=await requireBackend().rpc('transition_service_queue',{p_queue_id:current.id,p_next_status:status,p_note:status==='cancelled'?note.value.trim():''})
  if(result.error)throw new Error('Perubahan status antrean ditolak. Muat ulang data sebelum mencoba kembali.')
  if(seq===sequence){note.value='';showCancel.value=false;await load();if(!error.value)success.value='Status antrean berhasil diperbarui.';emit('changed')}
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Perubahan status gagal.'}
 finally{saving.value=false}
}
watch(()=>[props.requestId,props.villageId],()=>{date.value=today();note.value='';confirmed.value=false;showCancel.value=false;success.value='';void load()},{immediate:true})
</script>

<template>
 <section class="sq-panel" aria-label="Antrean pelayanan">
  <header class="sq-header"><div><h3><ListOrdered :size="20"/> Antrean pelayanan</h3><p>Nomor dan jadwal kunjungan pelayanan demonstrasi.</p></div><button type="button" class="sq-button" :disabled="loading||saving" aria-label="Muat ulang antrean" @click="load"><RefreshCw :size="17"/></button></header>
  <div v-if="error" class="sq-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div>
  <div v-if="success" class="sq-alert success" role="status"><CheckCircle2 :size="18"/>{{success}}</div>
  <div v-if="loading" class="sq-empty" role="status"><LoaderCircle :size="24" class="sq-spin"/> Memuat antrean...</div>
  <template v-else-if="queue">
   <article class="sq-ticket"><div class="sq-ticket-main"><Ticket :size="24"/><span>NOMOR ANTREAN</span><strong>{{ticketNumber}}</strong><span class="sq-status" :data-status="queue.status">{{labels[queue.status]||queue.status}}</span></div><div class="sq-ticket-info"><div><CalendarDays :size="19"/><div><small>Jadwal pelayanan</small><strong>{{formatDate(queue.queue_date)}}</strong></div></div><div v-if="queue.called_at"><Clock :size="19"/><div><small>Dipanggil pada</small><strong>{{formatTime(queue.called_at)}}</strong></div></div><div v-if="queue.served_at"><CheckCircle2 :size="19"/><div><small>Dilayani pada</small><strong>{{formatTime(queue.served_at)}}</strong></div></div><div v-if="queue.cancelled_at"><X :size="19"/><div><small>Dibatalkan pada</small><strong>{{formatTime(queue.cancelled_at)}}</strong></div></div></div></article>
   <div v-if="canManage" class="sq-actions"><button v-if="canCall" class="sq-button primary" type="button" :disabled="saving" @click="transition('called')">Panggil antrean</button><button v-if="canServe" class="sq-button primary" type="button" :disabled="saving" @click="transition('served')">Tandai telah dilayani</button><button v-if="canCancel&&!showCancel" class="sq-button danger-button" type="button" :disabled="saving" @click="showCancel=true">Batalkan antrean</button></div>
   <form v-if="showCancel&&canCancel" class="sq-form" @submit.prevent="transition('cancelled')"><label>Alasan pembatalan<textarea v-model="note" maxlength="1000" required rows="3"/></label><div class="sq-actions"><button type="button" class="sq-button" :disabled="saving" @click="showCancel=false;note=''">Kembali</button><button type="submit" class="sq-button danger-button" :disabled="saving||!note.trim()">Konfirmasi pembatalan</button></div></form>
   <details v-if="history.length" class="sq-history"><summary>Riwayat antrean</summary><article v-for="event in history" :key="event.id"><span class="sq-history-dot"></span><div><strong>{{labels[event.new_status]||event.new_status}}</strong><p v-if="event.note">{{event.note}}</p><small>{{formatTime(event.created_at)}}</small></div></article></details>
  </template>
  <template v-else-if="!error"><div class="sq-empty"><Ticket :size="24"/> Belum ada nomor antrean untuk permohonan ini.</div><form v-if="canCreate" class="sq-form" @submit.prevent="createQueue"><label>Tanggal pelayanan<input v-model="date" type="date" :min="today()" :max="maxDate()" required/></label><label class="sq-check"><input v-model="confirmed" type="checkbox" required/> Saya mengonfirmasi jadwal antrean demonstrasi ini.</label><button class="sq-button primary" type="submit" :disabled="saving||!confirmed">{{saving?'Memproses...':'Terbitkan nomor antrean'}}</button></form></template>
  <small class="sq-caption">Status antrean terpisah dari status penyelesaian permohonan. Nomor ini hanya berlaku untuk demonstrasi.</small>
 </section>
</template>

<style scoped>
.sq-panel{display:grid;gap:16px;border-top:1px solid var(--border,#e5e5ea);padding-top:22px;margin-top:22px;min-width:0}.sq-header,.sq-actions{display:flex;align-items:center;gap:10px;flex-wrap:wrap}.sq-header{justify-content:space-between}.sq-header h3{display:flex;align-items:center;gap:9px;font-size:16px;font-weight:650;margin:0}.sq-header p,.sq-caption{font-size:12px;color:var(--muted,#68686d);line-height:1.65;margin:6px 0 0}.sq-button{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:44px;padding:10px 15px;border:1px solid var(--border,#e5e5ea);background:var(--surface,#fff);color:inherit;border-radius:10px;font:inherit;font-size:12px;font-weight:600;cursor:pointer}.sq-button.primary{background:#047857;color:#fff;border-color:#047857}.sq-button.danger-button{color:#b91c1c;border-color:#fecaca}.sq-button:disabled{opacity:.5;cursor:not-allowed}.sq-ticket{display:grid;grid-template-columns:minmax(130px,1fr) 2fr;border:1px solid var(--border,#e5e5ea);border-radius:15px;overflow:hidden}.sq-ticket-main{display:grid;justify-items:center;align-content:center;gap:9px;background:var(--soft,#ecfdf5);color:var(--primary,#047857);padding:24px 14px;border-right:1px dashed var(--border,#e5e5ea)}.sq-ticket-main>span:first-of-type{font-size:10px;font-weight:700;letter-spacing:.08em}.sq-ticket-main>strong{font-size:52px;line-height:1.1;font-variant-numeric:tabular-nums;letter-spacing:-.05em}.sq-status{font-size:12px;padding:5px 10px;border-radius:8px;background:var(--surface,#fff);color:var(--text,#1d1d1f)}.sq-status[data-status=called]{background:#dbeafe;color:#1e40af}.sq-status[data-status=served]{background:#d1fae5;color:#065f46}.sq-status[data-status=cancelled]{background:#fee2e2;color:#991b1b}.sq-ticket-info{display:grid;align-content:center;gap:16px;padding:22px}.sq-ticket-info>div{display:flex;gap:12px;align-items:flex-start}.sq-ticket-info svg{color:var(--muted,#68686d);flex-shrink:0}.sq-ticket-info small{display:block;font-size:11px;color:var(--muted,#68686d);margin-bottom:5px}.sq-ticket-info strong{font-size:13px;line-height:1.5}.sq-form{display:grid;gap:14px;padding:16px;border:1px solid var(--border,#e5e5ea);border-radius:12px}.sq-form label{display:grid;gap:7px;font-size:13px;font-weight:600}.sq-form input:not([type=checkbox]),.sq-form textarea{width:100%;min-width:0;box-sizing:border-box;border:1px solid var(--border,#e5e5ea);background:var(--bg,#f5f5f7);color:inherit;border-radius:10px;padding:12px;font:inherit;font-weight:400;min-height:44px}.sq-form .sq-check{display:flex;align-items:flex-start;gap:10px;font-size:12px;font-weight:400}.sq-check input{accent-color:#047857;width:18px;height:18px;flex-shrink:0}.sq-form>.sq-button{justify-self:start}.sq-empty,.sq-alert{display:flex;align-items:flex-start;gap:10px;padding:15px;border-radius:11px;font-size:13px;line-height:1.6;background:var(--bg,#f5f5f7);color:var(--muted,#68686d)}.sq-alert svg,.sq-empty svg{flex-shrink:0}.sq-alert.danger{background:#fee2e2;color:#991b1b}.sq-alert.success{background:#d1fae5;color:#065f46}.sq-history{border-top:1px solid var(--border,#e5e5ea);padding-top:15px;font-size:12px}.sq-history summary{cursor:pointer;font-weight:650;color:var(--primary,#047857)}.sq-history article{display:flex;gap:12px;margin-top:16px}.sq-history-dot{width:9px;height:9px;margin-top:4px;border-radius:50%;background:#047857;flex-shrink:0}.sq-history article div{min-width:0;overflow-wrap:anywhere}.sq-history p{margin:5px 0;line-height:1.6}.sq-history small{display:block;color:var(--muted,#68686d);margin-top:5px}.sq-spin{animation:sq-spin 1s linear infinite}@keyframes sq-spin{to{transform:rotate(360deg)}}.sq-panel :is(button,input,textarea,summary):focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:560px){.sq-ticket{grid-template-columns:1fr}.sq-ticket-main{border-right:0;border-bottom:1px dashed var(--border,#e5e5ea)}.sq-ticket-info{padding:16px}.sq-actions>.sq-button{flex:1}}@media(prefers-reduced-motion:reduce){.sq-spin{animation:none}}
</style>
