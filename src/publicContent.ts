import { ref, shallowRef } from 'vue'
import { supabase, backendConfigured } from './supabase'

export type PublicEntry = {
  id: string
  village_id: string
  kind: string
  slug: string
  title: string
  summary: string
  body: string
  cover_url: string | null
  seo_title: string
  seo_description: string
  metadata: Record<string, unknown>
  published_at: string | null
}

export type PublicService = {
  id: string
  village_id: string
  slug: string
  name: string
  category: string
  description: string
  procedure_text: string
  sla_days: number | null
  fee_rupiah: number | null
  external_url: string | null
}

export type PublicVillage = { id: string; name: string; code: string }
export type PublicBudget = { id: string; village_id: string; fiscal_year: number; code: string; title: string; category: string; allocated_amount: number; realized_amount: number; realization_percent: number | null; source_label: string; source_date: string | null }
export type PublicProject = { id: string; village_id: string; title: string; category: string; description: string; location_label: string; planned_start: string | null; planned_end: string | null; status: string; progress: number }
export type PublicBusiness = { id: string; village_id: string; slug: string; name: string; category: string; description: string; location_label: string; contact_url: string | null; cover_url: string | null }

export function safePublicUrl(value: unknown): string | undefined {
  if(typeof value !== 'string' || !value.trim()) return undefined
  try {
    const url = new URL(value)
    if(url.protocol !== 'https:' || url.username || url.password) return undefined
    return url.href
  } catch { return undefined }
}

export function metadataText(entry: PublicEntry, key: string, fallback = ''): string {
  const value = entry.metadata?.[key]
  return typeof value === 'string' && value.trim() ? value.trim() : fallback
}

export function publicDate(value: unknown): string | null {
  if(typeof value !== 'string') return null
  if(/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    const date = new Date(value + 'T00:00:00Z')
    return Number.isFinite(date.getTime()) && date.toISOString().slice(0,10) === value ? value : null
  }
  const date = new Date(value)
  if(!Number.isFinite(date.getTime())) return null
  const parts = new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(date)
  const part = (type:string) => parts.find(p=>p.type===type)?.value || ''
  return `${part('year')}-${part('month')}-${part('day')}`
}

export function usePublicContent(){
  const villages = shallowRef<PublicVillage[]>([])
  const entries = shallowRef<PublicEntry[]>([])
  const catalog = shallowRef<PublicService[]>([])
  const budgets = shallowRef<PublicBudget[]>([])
  const projects = shallowRef<PublicProject[]>([])
  const businesses = shallowRef<PublicBusiness[]>([])
  const loading = ref(false)
  const states = ref({ villages:false, cms:false, catalog:false, budgets:false, businesses:false, projects:false })
  const errors = ref<string[]>([])
  let generation = 0
  async function refresh(){
    if(!backendConfigured || !supabase || loading.value) return
    const db = supabase
    const current = ++generation
    loading.value = true
    errors.value = []
    states.value = { villages:false, cms:false, catalog:false, budgets:false, businesses:false, projects:false }
    villages.value=[]; entries.value=[]; catalog.value=[]; budgets.value=[]; businesses.value=[]; projects.value=[]
    try {
      const territory = await db.from('villages').select('id,name,code').eq('active',true).eq('is_demo',true).order('name')
      if(current !== generation) return
      if(territory.error) throw new Error('Wilayah demonstrasi tidak dapat dimuat.')
      villages.value = territory.data || []
      states.value.villages = true
      const ids = villages.value.map(v=>v.id)
      if(!ids.length){states.value={villages:true,cms:true,catalog:true,budgets:true,businesses:true,projects:true};return}
      const now = new Date().toISOString()
      // Load published fiscal years independently of the current year.
      const results = await Promise.all([
        db.from('cms_entries').select('id,village_id,kind,slug,title,summary,body,cover_url,seo_title,seo_description,metadata,published_at').eq('status','published').eq('is_demo',true).not('published_at','is',null).lte('published_at',now).in('village_id',ids).order('published_at',{ascending:false}).limit(200),
        db.from('service_types').select('id,village_id,slug,name,category,description,procedure_text,sla_days,fee_rupiah,external_url').eq('active',true).eq('is_demo',true).in('village_id',ids).order('name').limit(200),
        db.from('public_budget_summary').select('id,village_id,fiscal_year,code,title,category,allocated_amount,realized_amount,realization_percent,source_label,source_date').in('village_id',ids).order('fiscal_year',{ascending:false}).order('code').limit(500),
        db.from('businesses').select('id,village_id,slug,name,category,description,location_label,contact_url,cover_url').eq('published',true).eq('moderation_status','approved').eq('consent_confirmed',true).eq('is_demo',true).in('village_id',ids).order('name').limit(200),
        db.from('development_projects').select('id,village_id,title,category,description,location_label,planned_start,planned_end,status,progress').eq('published',true).eq('is_demo',true).in('village_id',ids).order('title').limit(200)
      ])
      if(current !== generation) return
      const keys = ['cms','catalog','budgets','businesses','projects'] as const
      results.forEach((result,index)=>{
        if(result.error) errors.value.push(keys[index])
        else states.value[keys[index]]=true
      })
      if(!results[0].error) entries.value = (results[0].data || []) as PublicEntry[]
      if(!results[1].error) catalog.value = (results[1].data || []) as PublicService[]
      if(!results[2].error) budgets.value = (results[2].data || []) as PublicBudget[]
      if(!results[3].error) businesses.value = (results[3].data || []) as PublicBusiness[]
      if(!results[4].error) projects.value = (results[4].data || []) as PublicProject[]
    } catch(e) {
      if(current===generation) errors.value.push(e instanceof Error?e.message:'Backend tidak tersedia')
    } finally { if(current===generation) loading.value=false }
  }
  function dispose(){generation++;loading.value=false}
  const villageName=(id:string)=>villages.value.find(v=>v.id===id)?.name||'Wilayah simulasi'
  return { villages,entries,catalog,budgets,businesses,projects,loading,states,errors,refresh,dispose,villageName }
}
