<script setup lang="ts">
import { ref, computed, nextTick, onMounted, onBeforeUnmount, watch, type Component } from 'vue'
import { ArrowRight, ArrowUpRight, ChevronDown, Landmark, Users, MapPin, Map, Building, FileText, ChartNoAxesCombined, Wallet, CalendarDays, Trees, PhoneCall, CircleHelp, MessageSquareWarning, Store, HeartHandshake, FileClock, Info, LayoutGrid } from 'lucide-vue-next'
import { publicServices } from './pamulangServices'
import MobileNavigation from './MobileNavigation.vue'

type NavItem = { title: string; description: string; href: string; icon: Component; external?: boolean }
type NavColumn = { title: string; items: NavItem[] }
type NavGroup = { id: string; label: string; columns: NavColumn[]; featured: NavItem[] }
const props = defineProps<{ mobileOpen: boolean }>()
const emit = defineEmits<{ 'update:mobileOpen': [value: boolean] }>()
const root = ref<HTMLElement | null>(null)
const active = ref<string | null>(null)
const pinned = ref(false)
let closeTimer: ReturnType<typeof setTimeout> | undefined
const iconMap: Record<string, Component> = { Users, MapPin, Store, Building, HeartHandshake, FileText, FileClock, MessageSquareWarning }
const item = (title: string, description: string, href: string, icon: Component): NavItem => ({ title, description, href, icon })
const serviceItems = publicServices.map(s => ({ title: s.title, description: s.description, href: s.externalUrl || '#kontak', icon: iconMap[s.icon] || FileText, external: Boolean(s.externalUrl), category: s.category }))
const groups: NavGroup[] = [
 { id: 'profil', label: 'Profil', columns: [
  { title: 'Pemerintahan kecamatan', items: [item('Profil Kecamatan','Identitas dan gambaran Kecamatan Pamulang.','#profil',Landmark),item('Pimpinan Kecamatan','Profil camat, sekretaris, dan prioritas kerja.','#pimpinan',Users)] },
  { title: 'Wilayah administratif', items: [item('Daftar Kelurahan','Kenali delapan kelurahan di Kecamatan Pamulang.','#kelurahan',Building),item('Peta Kecamatan','Lokasi dan batas wilayah berdasarkan data referensi.','#peta',Map)] }
 ], featured: [item('Kantor Kecamatan','Alamat dan informasi kunjungan.','#kontak',MapPin),item('Pamulang dalam Angka','Statistik penduduk dan wilayah.','#statistik',ChartNoAxesCombined)] },
 { id: 'layanan', label: 'Layanan', columns: [
  { title: 'Kependudukan', items: serviceItems.filter(s => s.category === 'Kependudukan') },
  { title: 'Administrasi dan usaha', items: serviceItems.filter(s => s.category === 'Administrasi' || s.category === 'Usaha') }
 ], featured: [item('Semua Layanan','Lihat katalog layanan yang tersedia.','#layanan',LayoutGrid),item('Pengaduan Warga','Temukan saluran bantuan dan pengaduan.','#kontak',MessageSquareWarning)] },
 { id: 'data', label: 'Data Wilayah', columns: [
  { title: 'Statistik dan keterbukaan', items: [item('Statistik Wilayah','Data penduduk, kepadatan, luas, dan demografi.','#statistik',ChartNoAxesCombined),item('Transparansi Anggaran','Ringkasan anggaran dengan penanda data simulasi.','#transparansi',Wallet)] },
  { title: 'Geografi', items: [item('Peta Interaktif','Jelajahi lokasi fasilitas melalui peta Leaflet.','#peta',Map),item('Kelurahan','Daftar wilayah administratif Pamulang.','#kelurahan',Building)] }
 ], featured: [item('Fasilitas Publik','Cari fasilitas kesehatan, pendidikan, dan transportasi.','#peta',MapPin)] },
 { id: 'informasi', label: 'Informasi', columns: [
  { title: 'Kabar kecamatan', items: [item('Berita Wilayah','Informasi pemerintahan dan pembangunan.','#berita',FileText),item('Agenda Kegiatan','Kalender dan rencana kegiatan masyarakat.','#agenda',CalendarDays)] },
  { title: 'Dokumentasi', items: [item('Galeri Pamulang','Foto ruang publik dan ikon wilayah.','#galeri',Trees),item('Profil Wilayah','Mengenal Kecamatan Pamulang.','#profil',Landmark)] }
 ], featured: [item('Berita Kecamatan','Baca informasi dan artikel sumber.','#berita',ArrowUpRight)] },
 { id: 'bantuan', label: 'Bantuan', columns: [
  { title: 'Bantuan warga', items: [item('Pertanyaan Umum','Jawaban atas pertanyaan mengenai layanan.','#faq',CircleHelp),item('Pengaduan dan Kontak','Direktori saluran bantuan terkait.','#kontak',MessageSquareWarning)] },
  { title: 'Kunjungan kantor', items: [item('Jam Pelayanan','Informasi jadwal kantor kecamatan.','#kontak',FileClock),item('Alamat Kantor','Informasi lokasi dan petunjuk kunjungan.','#kontak',MapPin)] }
 ], featured: [item('Kontak Penting','Daftar kontak instansi beserta status verifikasi.','#kontak',PhoneCall)] }
]
const activeGroup = computed(() => groups.find(g => g.id === active.value))
function clearClose() { if (closeTimer !== undefined) { clearTimeout(closeTimer); closeTimer = undefined } }
function closeAll(restoreFocus = false) {
 clearClose()
 const previous = active.value
 const wasMobile = props.mobileOpen
 active.value = null
 pinned.value = false
 emit('update:mobileOpen', false)
 if (restoreFocus) nextTick(() => { if (wasMobile) document.querySelector<HTMLElement>('[data-mega-toggle]')?.focus(); else if (previous) document.getElementById('mega-trigger-' + previous)?.focus() })
}
function hoverOpen(event: PointerEvent, id: string) {
 if (event.pointerType !== 'mouse' || !window.matchMedia('(min-width: 1081px) and (hover: hover)').matches) return
 clearClose()
 if (active.value !== id) pinned.value = false
 active.value = id
}
function scheduleClose(event: PointerEvent) {
 if (event.pointerType !== 'mouse' || props.mobileOpen || pinned.value) return
 clearClose()
 closeTimer = setTimeout(() => { if (!root.value?.querySelector('.mega-panel')?.contains(document.activeElement)) { active.value = null; pinned.value = false } }, 160)
}
function toggle(id: string) {
 clearClose()
 if (active.value === id && (pinned.value || props.mobileOpen)) { active.value = null; pinned.value = false; return }
 active.value = id
 pinned.value = true
}
async function openFromKeyboard(id: string) {
 clearClose(); active.value = id; pinned.value = true
 await nextTick()
 document.getElementById('mega-panel-' + id)?.querySelector<HTMLElement>('a')?.focus()
}
function onOutside(event: PointerEvent) {
 const target = event.target
 if (!(target instanceof Element)) return
 if (props.mobileOpen || root.value?.contains(target) || target.closest('[data-mega-toggle]')) return
 if (active.value || props.mobileOpen) closeAll()
}
function onFocusOut(event: FocusEvent) {
 if (event.relatedTarget instanceof Node && !root.value?.contains(event.relatedTarget) && !(event.relatedTarget instanceof Element && event.relatedTarget.closest('[data-mega-toggle]'))) closeAll()
}
function onEscape(event: KeyboardEvent) {
 if (event.key === 'Escape' && active.value && !props.mobileOpen) { event.preventDefault(); closeAll(true) }
}
function onResize() { if (window.matchMedia('(min-width: 1081px)').matches && props.mobileOpen) closeAll(); else if (window.matchMedia('(max-width: 1080px)').matches && !props.mobileOpen) { active.value = null; pinned.value = false } }
watch(() => props.mobileOpen, value => { if (!value) { active.value = null; pinned.value = false; clearClose() } })
onMounted(() => { document.addEventListener('pointerdown', onOutside); document.addEventListener('keydown', onEscape); window.addEventListener('resize', onResize) })
onBeforeUnmount(() => { clearClose(); document.removeEventListener('pointerdown', onOutside); document.removeEventListener('keydown', onEscape); window.removeEventListener('resize', onResize) })
</script>

<template>
 <nav ref="root" id="pamulang-desktop-navigation" class="mega-nav" aria-label="Navigasi utama" @pointerleave="scheduleClose" @pointerenter="clearClose" @focusout="onFocusOut">
  <a class="mega-home" href="#beranda" @click="closeAll()" @pointerenter="hoverOpen($event, '')">Beranda</a>
  <div v-for="group in groups" :key="group.id" class="mega-group">
   <button :id="'mega-trigger-' + group.id" type="button" class="mega-trigger" :class="{'is-active': active === group.id}" :aria-expanded="active === group.id" :aria-controls="'mega-panel-' + group.id" @pointerenter="hoverOpen($event, group.id)" @click="toggle(group.id)" @keydown.down.prevent="openFromKeyboard(group.id)">
    {{ group.label }} <ChevronDown :size="14" aria-hidden="true" />
   </button>
   <Transition name="mega-reveal">
    <div v-if="active === group.id" :id="'mega-panel-' + group.id" class="mega-panel" :aria-labelledby="'mega-trigger-' + group.id" @pointerenter="clearClose">
     <div class="mega-panel-inner">
      <div v-for="column in group.columns" :key="column.title" class="mega-column">
       <h2 class="mega-column-label">{{ column.title }}</h2>
       <a v-for="entry in column.items" :key="entry.title" class="mega-item" :href="entry.href" :target="entry.external ? '_blank' : undefined" :rel="entry.external ? 'noopener noreferrer' : undefined" @click="closeAll()">
        <span class="mega-item-icon"><component :is="entry.icon" :size="21" :stroke-width="1.7" aria-hidden="true" /></span>
        <span class="mega-item-copy"><strong>{{ entry.title }}</strong><small>{{ entry.description }}</small></span>
        <ArrowUpRight v-if="entry.external" class="mega-item-arrow" :size="15" aria-hidden="true" />
       </a>
      </div>
      <aside class="mega-featured">
       <h2 class="mega-column-label">Akses cepat</h2>
       <a v-for="entry in group.featured" :key="entry.title" class="mega-feature-card" :href="entry.href" @click="closeAll()">
        <span class="mega-feature-icon"><component :is="entry.icon" :size="24" :stroke-width="1.7" aria-hidden="true" /></span>
        <span class="mega-item-copy"><strong>{{ entry.title }}</strong><small>{{ entry.description }}</small></span>
        <ArrowRight :size="16" aria-hidden="true" />
       </a>
       <a class="mega-more" href="#layanan" @click="closeAll()">Lihat semua layanan <ArrowRight :size="15" aria-hidden="true" /></a>
      </aside>
     </div>
    </div>
   </Transition>
  </div>
 </nav>
 <MobileNavigation :open="mobileOpen" :groups="groups" @close="closeAll()"/>
</template>

<style>
/* Isolated navigation styles; no changes to the content sections. */
.mega-nav{display:flex;align-items:center;align-self:stretch;gap:4px;min-width:0}
.mega-group{display:flex;align-items:center;height:100%}
.mega-trigger,.mega-home{display:inline-flex;align-items:center;justify-content:center;gap:6px;border:0;border-radius:9px;background:transparent;color:var(--text);padding:11px 12px;font-size:13px;font-weight:600;line-height:1.4;white-space:nowrap;transition:background .15s,color .15s}
.mega-trigger:hover,.mega-trigger.is-active,.mega-home:hover{background:var(--soft);color:var(--primary)}
.mega-trigger>svg{flex-shrink:0;transition:transform .18s}.mega-trigger.is-active>svg{transform:rotate(180deg)}
.mega-panel{position:absolute;left:0;right:0;top:100%;background:var(--surface);border-top:1px solid var(--border);border-bottom:1px solid var(--border);box-shadow:0 18px 35px #0f172a18;max-height:calc(100dvh - 116px);overflow-y:auto;overscroll-behavior:contain;z-index:40}
.mega-panel-inner{width:min(1280px,calc(100% - 64px));margin-inline:auto;display:grid;grid-template-columns:1fr 1fr 1fr;gap:32px;padding:32px 0 36px}
.mega-column,.mega-featured{min-width:0}.mega-column-label{font-family:Inter,Arial,sans-serif;font-size:11px;letter-spacing:1px;text-transform:uppercase;color:var(--muted);font-weight:700;margin:0 0 19px;line-height:1.5}
.mega-item{display:flex;align-items:flex-start;gap:12px;padding:12px 10px;margin:0 -10px 6px;border-radius:10px;transition:background .15s;white-space:normal}.mega-item:hover,.mega-item:focus-visible{background:var(--soft)}
.mega-item-icon{width:40px;height:40px;display:grid;place-items:center;border-radius:10px;background:var(--soft);color:var(--primary);flex-shrink:0}
.mega-item-copy{display:flex;flex-direction:column;gap:4px;min-width:0;flex:1}.mega-item-copy strong{font-size:13px;font-weight:700;line-height:1.5;color:var(--text)}.mega-item-copy small{font-size:12px;line-height:1.65;color:var(--muted);font-weight:400}.mega-item-arrow{color:var(--primary);flex-shrink:0;margin-top:4px}
.mega-featured{border-left:1px solid var(--border);padding-left:28px}.mega-feature-card{display:flex;align-items:center;gap:12px;border:1px solid var(--border);background:var(--bg);padding:14px;border-radius:12px;margin-bottom:12px;transition:background .15s,border-color .15s}.mega-feature-card:hover{background:var(--soft);border-color:var(--primary)}.mega-feature-icon{width:48px;height:48px;display:grid;place-items:center;border-radius:9px;background:var(--soft);color:var(--primary);flex-shrink:0}.mega-feature-card>svg{flex-shrink:0;color:var(--primary)}.mega-more{display:inline-flex;align-items:center;gap:8px;font-size:12px;font-weight:700;color:var(--primary);margin-top:12px}.mega-more:hover{text-decoration:underline;text-underline-offset:4px}
.mega-reveal-enter-active,.mega-reveal-leave-active{transition:opacity .16s ease,transform .16s ease}.mega-reveal-enter-from,.mega-reveal-leave-to{opacity:0;transform:translateY(-5px)}.mega-reveal-leave-active{pointer-events:none}
@media(min-width:1081px) and (max-width:1200px){.mega-trigger,.mega-home{padding:10px 8px;font-size:12px}.mega-nav{gap:1px}.mega-panel-inner{gap:24px}.mega-featured{padding-left:20px}}
@media(max-width:1080px){.site-header .menu-button[data-mega-toggle]{display:inline-grid}.mega-nav{display:none;position:absolute;top:100%;left:0;right:0;background:var(--surface);border-bottom:1px solid var(--border);box-shadow:0 16px 30px #0f172a18;max-height:calc(100dvh - 116px);overflow-y:auto;overscroll-behavior:contain;padding:12px 24px 20px;z-index:40}.mega-nav.mobile-open{display:block}.mega-group{display:block;height:auto;border-bottom:1px solid var(--border)}.mega-home,.mega-trigger{display:flex;width:100%;justify-content:space-between;text-align:left;padding:15px 10px;font-size:14px;border-radius:8px}.mega-home{border-bottom:1px solid var(--border)}.mega-panel{position:static;max-height:none;overflow:visible;border:0;box-shadow:none;transform:none}.mega-panel-inner{width:100%;display:grid;grid-template-columns:1fr 1fr;gap:20px;padding:16px 10px 24px}.mega-featured{grid-column:1/-1;border-left:0;border-top:1px solid var(--border);padding:18px 0 0}.mega-column-label{margin-bottom:8px}.mega-item{margin:0 0 4px;padding:10px 4px}.mega-feature-card{max-width:520px}.mega-item-icon{width:36px;height:36px}}
@media(max-width:640px){.mega-nav{padding:8px 15px 18px;max-height:calc(100dvh - 96px)}.mega-panel-inner{grid-template-columns:1fr;gap:18px;padding:12px 4px 18px}.mega-featured{grid-column:auto}.mega-item-copy strong{font-size:13px}.mega-item-copy small{font-size:12px}.mega-item{gap:10px}.mega-feature-card{padding:12px}.mega-feature-icon{width:40px;height:40px}}
@media(prefers-reduced-motion:reduce){.mega-reveal-enter-active,.mega-reveal-leave-active{transition:none!important}}
</style>
