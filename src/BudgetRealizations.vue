<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Wallet, Plus, Pencil, RefreshCw, AlertCircle, CheckCircle2, LoaderCircle, Inbox } from 'lucide-vue-next'
import { useAuthStore } from './auth'
import { requireBackend } from './supabase'
const props=defineProps<{budgetId:string;villageId:string}>()
type Budget={id:string;fiscal_year:number;allocated_amount:number;published:boolean}
type Transaction={id:string;transaction_date:string;amount:number;description:string;reference_label:string;published:boolean}
const auth=useAuthStore()
const budget=ref<Budget|null>(null),transactions=ref<Transaction[]>([])
const loading=ref(false),saving=ref(false),error=ref(''),success=ref('')
const editor=ref(false),editingId=ref<string|null>(null),transactionDate=ref(''),amount=ref<number|string>(''),description=ref(''),reference=ref(''),published=ref(false),confirmed=ref(false)
const page=ref(0),pageSize=10
let sequence=0
const canManage=computed(()=>auth.authorized&&auth.effectiveAssignments.some(a=>a.village_id===props.villageId&&!a.neighborhood_id&&a.permissions.includes('budgets.manage')))
const allocated=computed(()=>Number(budget.value?.allocated_amount||0))
const total=computed(()=>transactions.value.reduce((sum,t)=>sum+Number(t.amount),0))
const remaining=computed(()=>allocated.value-total.value)
const editingAmount=computed(()=>Number(transactions.value.find(t=>t.id===editingId.value)?.amount||0))
const maximum=computed(()=>remaining.value+editingAmount.value)
const percent=computed(()=>allocated.value>0?total.value/allocated.value*100:null)
const visibleTransactions=computed(()=>transactions.value.slice(page.value*pageSize,(page.value+1)*pageSize))
const totalPages=computed(()=>Math.max(1,Math.ceil(transactions.value.length/pageSize)))
const currency=(value:number)=>new Intl.NumberFormat('id-ID',{style:'currency',currency:'IDR',minimumFractionDigits:2,maximumFractionDigits:2}).format(value)
const today=()=>new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date())
const dateLabel=(value:string)=>new Intl.DateTimeFormat('id-ID',{dateStyle:'medium',timeZone:'Asia/Jakarta'}).format(new Date(value+'T12:00:00+07:00'))
function closeEditor(){editor.value=false;editingId.value=null;confirmed.value=false}
async function load(){
 const seq=++sequence
 loading.value=true;error.value='';success.value='';budget.value=null;transactions.value=[];page.value=0
 try{
  if(!canManage.value)throw new Error('Kewenangan pengelolaan anggaran tidak tersedia.')
  const db=requireBackend()
  const b=await db.from('budgets').select('id,fiscal_year,allocated_amount,published').eq('id',props.budgetId).eq('village_id',props.villageId).eq('is_demo',true).single()
  if(seq!==sequence)return
  if(b.error||!b.data)throw new Error('Program anggaran tidak tersedia.')
  const rows:Transaction[]=[]
  for(let offset=0;;offset+=500){
   const result=await db.from('budget_realizations').select('id,transaction_date,amount,description,reference_label,published').eq('budget_id',props.budgetId).eq('village_id',props.villageId).eq('is_demo',true).order('transaction_date',{ascending:false}).order('id').range(offset,offset+499)
   if(seq!==sequence)return
   if(result.error)throw new Error('Riwayat realisasi belum dapat dimuat.')
   const batch=(result.data||[]) as Transaction[]
   rows.push(...batch)
   if(batch.length<500)break
  }
  budget.value=b.data;transactions.value=rows
 }catch(e){if(seq===sequence)error.value=e instanceof Error?e.message:'Data anggaran tidak tersedia.'}
 finally{if(seq===sequence)loading.value=false}
}
function openEditor(row?:Transaction){
 if(!canManage.value||!budget.value||saving.value||loading.value)return
 editingId.value=row?.id||null
 transactionDate.value=row?.transaction_date||(today().startsWith(String(budget.value.fiscal_year)+'-')?today():`${budget.value.fiscal_year}-01-01`)
 amount.value=row?Number(row.amount):'';description.value=row?.description||'';reference.value=row?.reference_label||'';published.value=row?.published||false;confirmed.value=false;editor.value=true;error.value='';success.value=''
}
async function save(){
 if(!canManage.value||!budget.value||saving.value||loading.value||!confirmed.value)return
 error.value='';success.value=''
 const value=Number(amount.value)
 if(!Number.isFinite(value)||value<=0||value>maximum.value+0.000001||!Number.isSafeInteger(Math.round(value*100))){error.value='Nominal harus positif dan tidak boleh melebihi sisa pagu.';return}
 if(!transactionDate.value.startsWith(String(budget.value.fiscal_year)+'-')){error.value='Tanggal transaksi harus sesuai tahun anggaran.';return}
 if(description.value.trim().length<5){error.value='Isi deskripsi transaksi minimal lima karakter.';return}
 const payload={transaction_date:transactionDate.value,amount:value,description:description.value.trim(),reference_label:reference.value.trim(),published:published.value}
 saving.value=true
 try{
  const db=requireBackend()
  const result=editingId.value?await db.from('budget_realizations').update(payload).eq('id',editingId.value).eq('budget_id',props.budgetId).eq('village_id',props.villageId).select('id').single():await db.from('budget_realizations').insert({...payload,budget_id:props.budgetId,village_id:props.villageId}).select('id').single()
  if(result.error||!result.data)throw new Error('Transaksi ditolak. Periksa pagu, tahun anggaran, dan kewenangan Anda.')
  closeEditor();await load();if(!error.value)success.value='Transaksi realisasi berhasil disimpan.'
 }catch(e){error.value=e instanceof Error?e.message:'Transaksi gagal disimpan.'}
 finally{saving.value=false}
}
watch(()=>[props.budgetId,props.villageId],()=>{closeEditor();void load()},{immediate:true})
</script>
<template>
<section class="br-panel">
 <div class="br-header"><div><h3>Realisasi anggaran</h3><p>Catat dan tinjau transaksi program demonstrasi.</p></div><button type="button" class="br-button" :disabled="loading||saving" @click="load"><RefreshCw :size="16"/> Muat ulang</button></div>
 <div v-if="error" class="br-alert danger" role="alert"><AlertCircle :size="18"/>{{error}}</div><div v-if="success" class="br-alert success" role="status"><CheckCircle2 :size="18"/>{{success}}</div>
 <div v-if="loading" class="br-empty" role="status"><LoaderCircle :size="24"/> Memuat transaksi...</div>
 <template v-else-if="budget">
  <div class="br-metrics"><article><small>Pagu anggaran</small><strong>{{currency(allocated)}}</strong></article><article><small>Realisasi tercatat</small><strong>{{currency(total)}}</strong></article><article><small>Sisa pagu</small><strong>{{currency(remaining)}}</strong></article></div>
  <div class="br-progress"><span>Realisasi tercatat: {{percent===null?'Tidak tersedia':percent.toLocaleString('id-ID',{maximumFractionDigits:2})+'%'}}</span><div><span :style="{width:Math.max(0,Math.min(100,percent??0))+'%'}"/></div></div>
  <p class="br-help">Ringkasan internal mencakup seluruh transaksi yang tercatat, termasuk transaksi belum terpublikasi dan bertanggal mendatang. Ringkasan publik menggunakan transaksi terpublikasi hingga tanggal berjalan.</p>
  <button v-if="canManage&&!editor" type="button" class="br-button primary" :disabled="saving||remaining<=0" @click="openEditor()"><Plus :size="16"/> Tambah realisasi</button>
  <form v-if="editor" class="br-form" @submit.prevent="save"><h4>{{editingId?'Perbarui transaksi':'Transaksi realisasi baru'}}</h4><label>Tanggal transaksi<input v-model="transactionDate" type="date" required :min="budget.fiscal_year+'-01-01'" :max="budget.fiscal_year+'-12-31'" :disabled="saving"/></label><label>Nominal (Rp)<input v-model="amount" type="number" min="0.01" :max="maximum" step="0.01" required :disabled="saving"/><small>Maksimum {{currency(maximum)}}</small></label><label>Deskripsi<textarea v-model="description" minlength="5" maxlength="2000" rows="3" required :disabled="saving"/></label><label>Referensi sintetis<input v-model="reference" maxlength="120" :disabled="saving"/></label><label class="br-check"><input v-model="published" type="checkbox" :disabled="saving"/> Publikasikan transaksi</label><label class="br-check"><input v-model="confirmed" type="checkbox" required :disabled="saving"/> Saya telah memeriksa transaksi dan hanya menggunakan data sintetis.</label><p class="br-help">Transaksi hanya tampil kepada publik jika program induk juga terpublikasi dan tanggal transaksi tidak melampaui hari ini.</p><div class="br-actions"><button type="button" class="br-button" :disabled="saving" @click="closeEditor">Batal</button><button class="br-button primary" :disabled="saving||!confirmed" type="submit">{{saving?'Menyimpan...':'Simpan transaksi'}}</button></div></form>
  <div v-if="!transactions.length" class="br-empty"><Inbox :size="25"/> Belum ada transaksi realisasi.</div>
  <div v-else class="br-table" tabindex="0" aria-label="Riwayat realisasi anggaran"><table><thead><tr><th scope="col">Tanggal</th><th scope="col">Transaksi</th><th scope="col">Nominal</th><th scope="col">Publikasi</th><th scope="col">Tindakan</th></tr></thead><tbody><tr v-for="row in visibleTransactions" :key="row.id"><td>{{dateLabel(row.transaction_date)}}</td><td>{{row.description}}<small>{{row.reference_label||'Tanpa referensi'}}</small></td><td>{{currency(Number(row.amount))}}</td><td>{{row.published?'Terpublikasi':'Internal'}}</td><td><button v-if="canManage" type="button" class="br-button" :disabled="saving||editor" @click="openEditor(row)"><Pencil :size="14"/> Edit</button></td></tr></tbody></table></div>
  <div v-if="transactions.length" class="br-actions"><small>{{transactions.length}} transaksi | Halaman {{page+1}} / {{totalPages}}</small><button type="button" class="br-button" :disabled="page===0" @click="page--">Sebelumnya</button><button type="button" class="br-button" :disabled="page+1>=totalPages" @click="page++">Berikutnya</button></div>
 </template>
</section>
</template>
<style scoped>
.br-panel{display:grid;gap:16px;min-width:0;border-top:1px solid var(--border,#e5e5ea);padding-top:22px;margin-top:18px}.br-header,.br-actions{display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap}.br-panel h3{font-size:17px;font-weight:650;margin:0}.br-panel h4{font-size:15px;margin:0}.br-panel p,.br-help,.br-panel small{font-size:12px;line-height:1.65;color:var(--muted,#68686d)}.br-metrics{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}.br-metrics article,.br-form{display:grid;gap:10px;padding:16px;border:1px solid var(--border,#e5e5ea);background:var(--bg,#f5f5f7);border-radius:12px;min-width:0}.br-metrics strong{font-size:18px;overflow-wrap:anywhere;font-variant-numeric:tabular-nums}.br-progress{display:grid;gap:8px;font-size:12px}.br-progress>div{height:8px;background:var(--border,#e5e5ea);border-radius:8px;overflow:hidden}.br-progress>div>span{display:block;height:100%;background:#047857}.br-button{display:inline-flex;justify-content:center;align-items:center;gap:7px;min-height:44px;padding:10px 13px;border:1px solid var(--border,#e5e5ea);border-radius:10px;background:var(--surface,#fff);color:inherit;font:inherit;font-size:12px;font-weight:600;cursor:pointer;justify-self:start}.br-button.primary{background:#047857;color:#fff;border-color:#047857}.br-button:disabled{opacity:.5;cursor:not-allowed}.br-form{gap:15px}.br-form label{display:grid;gap:7px;font-size:13px;font-weight:600}.br-form input:not([type=checkbox]),.br-form textarea{box-sizing:border-box;width:100%;min-width:0;padding:11px;border:1px solid var(--border,#e5e5ea);border-radius:9px;background:var(--surface,#fff);color:inherit;font:inherit}.br-form .br-check{display:flex;align-items:flex-start;gap:9px;font-size:12px;font-weight:400}.br-check input{accent-color:#047857;width:18px;height:18px;flex-shrink:0}.br-table{overflow:auto;width:100%;border:1px solid var(--border,#e5e5ea);border-radius:10px}.br-table table{width:100%;min-width:570px;border-collapse:collapse;text-align:left;font-size:12px}.br-table th,.br-table td{padding:12px;border-bottom:1px solid var(--border,#e5e5ea);line-height:1.6}.br-table th{background:var(--bg,#f5f5f7)}.br-table td small{display:block}.br-empty{display:flex;align-items:center;justify-content:center;gap:10px;padding:26px 12px;text-align:center;color:var(--muted,#68686d);font-size:13px}.br-alert{display:flex;gap:9px;padding:13px;border-radius:10px;font-size:12px;line-height:1.6}.br-alert.danger{background:#fee2e2;color:#991b1b}.br-alert.success{background:#d1fae5;color:#065f46}.br-panel :is(button,input,textarea,[tabindex]):focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:650px){.br-metrics{grid-template-columns:1fr}.br-actions>small{width:100%}}
</style>
