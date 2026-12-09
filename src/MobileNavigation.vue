<script setup lang="ts">
import { ref, computed, watch, nextTick, onBeforeUnmount } from 'vue'
import { ArrowRight, ArrowLeft, ArrowUpRight, X, Landmark } from 'lucide-vue-next'
import { identity, media } from './pamulangData'

type Entry = { title: string; description: string; href: string; external?: boolean }
type Group = { id: string; label: string; columns: { title: string; items: Entry[] }[]; featured: Entry[] }
const props = defineProps<{ open: boolean; groups: Group[] }>()
const emit = defineEmits<{ close: [] }>()
const panel = ref<HTMLElement | null>(null)
const content = ref<HTMLElement | null>(null)
const closeButton = ref<HTMLButtonElement | null>(null)
const selected = ref<string | null>(null)
const direction = ref<'forward' | 'back'>('forward')
const logoFailed = ref(false)
const logo = media.find(image => image.usage === 'logo')
const currentGroup = computed(() => props.groups.find(group => group.id === selected.value))
let locked = false
let previousBodyOverflow = ''
let previousHtmlOverflow = ''
let previousInert = false
let appRoot: HTMLElement | null = null
let opener: HTMLElement | null = null
let restoreFocus = true

function lockPage() {
 if (locked) return
 locked = true
 opener = document.activeElement instanceof HTMLElement ? document.activeElement : null
 previousBodyOverflow = document.body.style.overflow
 previousHtmlOverflow = document.documentElement.style.overflow
 document.body.style.overflow = 'hidden'
 document.documentElement.style.overflow = 'hidden'
 appRoot = document.getElementById('app')
 if (appRoot) { previousInert = appRoot.inert; appRoot.inert = true }
 document.addEventListener('keydown', onKeydown, true)
 document.addEventListener('focusin', onFocusIn, true)
}
function unlockPage() {
 if (!locked) return
 locked = false
 document.body.style.overflow = previousBodyOverflow
 document.documentElement.style.overflow = previousHtmlOverflow
 if (appRoot) appRoot.inert = previousInert
 document.removeEventListener('keydown', onKeydown, true)
 document.removeEventListener('focusin', onFocusIn, true)
 appRoot = null
 if (restoreFocus && opener?.isConnected) opener.focus({ preventScroll: true })
 opener = null
 restoreFocus = true
}
async function openGroup(id: string) {
 direction.value = 'forward'
 selected.value = id
 await nextTick()
 content.value?.scrollTo({ top: 0, behavior: 'instant' })
 panel.value?.querySelector<HTMLElement>('[data-mobile-back]')?.focus({ preventScroll: true })
}
async function goBack() {
 const id = selected.value
 direction.value = 'back'
 selected.value = null
 await nextTick()
 content.value?.scrollTo({ top: 0, behavior: 'instant' })
 if (id) document.getElementById('mobile-group-' + id)?.focus({ preventScroll: true })
}
async function navigate(event: MouseEvent, href: string, external = false) {
 if (external || !href.startsWith('#')) { emit('close'); return }
 event.preventDefault()
 restoreFocus = false
 emit('close')
 await nextTick()
 const target = document.getElementById(href.slice(1))
 if (!target) return
 if (window.location.hash !== href) window.history.pushState(null, '', href)
 if (!target.hasAttribute('tabindex')) target.setAttribute('tabindex', '-1')
 target.focus({ preventScroll: true })
 target.scrollIntoView({ behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth', block: 'start' })
}
function onFocusIn(event: FocusEvent) {
 if (!props.open || !panel.value || !(event.target instanceof Node)) return
 if (!panel.value.contains(event.target)) closeButton.value?.focus({ preventScroll: true })
}
function onKeydown(event: KeyboardEvent) {
 if (!props.open) return
 if (event.key === 'Escape') {
  event.preventDefault(); event.stopImmediatePropagation()
  if (selected.value) void goBack(); else emit('close')
  return
 }
 if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') { event.preventDefault(); event.stopImmediatePropagation(); return }
 if (event.key !== 'Tab' || !panel.value) return
 const focusable = [...panel.value.querySelectorAll<HTMLElement>('a[href], button:not([disabled])')].filter(el => el.getClientRects().length > 0)
 const first = focusable[0], last = focusable[focusable.length - 1]
 if (!first || !last) return
 if (event.shiftKey && (document.activeElement === first || !panel.value.contains(document.activeElement))) { event.preventDefault(); last.focus() }
 else if (!event.shiftKey && (document.activeElement === last || !panel.value.contains(document.activeElement))) { event.preventDefault(); first.focus() }
}
watch(() => props.open, async value => {
 if (value) {
  selected.value = null
  direction.value = 'forward'
  lockPage()
  await nextTick()
  if (props.open) closeButton.value?.focus({ preventScroll: true })
 } else { unlockPage(); selected.value = null }
})
onBeforeUnmount(unlockPage)
</script>

<template>
 <Teleport to="body">
  <Transition name="mobile-nav-overlay">
   <div v-if="open" id="pamulang-mega-navigation" ref="panel" class="mobile-nav-overlay" role="dialog" aria-modal="true" aria-label="Navigasi Pamulang Digital">
    <header class="mobile-nav-header">
     <a href="#beranda" class="mobile-nav-brand" aria-label="Pamulang Digital, beranda" @click="navigate($event, '#beranda')">
      <img v-if="logo && !logoFailed" :src="logo.url" alt="" @error="logoFailed = true" />
      <Landmark v-else :size="25" :stroke-width="1.8" aria-hidden="true" />
     </a>
     <a href="#layanan" class="mobile-nav-cta" @click="navigate($event, '#layanan')">Layanan publik <ArrowUpRight :size="17" aria-hidden="true" /></a>
     <button ref="closeButton" type="button" class="mobile-nav-close" aria-label="Tutup navigasi" @click="emit('close')"><X :size="28" :stroke-width="1.7" aria-hidden="true" /></button>
    </header>
    <div ref="content" class="mobile-nav-scroll">
     <nav v-if="!currentGroup" key="root" class="mobile-nav-screen" :class="'mobile-nav-direction-' + direction" aria-label="Menu utama">
      <div class="mobile-nav-main-links">
       <a href="#beranda" class="mobile-nav-main-link" @click="navigate($event, '#beranda')">Beranda <ArrowRight :size="26" :stroke-width="1.6" aria-hidden="true" /></a>
       <button v-for="group in groups" :id="'mobile-group-' + group.id" :key="group.id" type="button" class="mobile-nav-main-link" @click="openGroup(group.id)">{{ group.label }} <ArrowRight :size="26" :stroke-width="1.6" aria-hidden="true" /></button>
      </div>
      <div class="mobile-nav-secondary">
       <a v-for="portal in identity.portals" :key="portal.label" :href="portal.url" target="_blank" rel="noopener noreferrer" @click="navigate($event, portal.url, true)">{{ portal.label }} <ArrowUpRight :size="22" :stroke-width="1.6" aria-hidden="true" /></a>
       <a href="#kontak" @click="navigate($event, '#kontak')">Kontak Kecamatan <ArrowRight :size="22" :stroke-width="1.6" aria-hidden="true" /></a>
       <p class="mobile-nav-disclaimer">Pamulang Digital Â· Portal informasi nonresmi</p>
      </div>
     </nav>
     <nav v-else :key="currentGroup.id" class="mobile-nav-screen mobile-nav-subscreen mobile-nav-forward" :aria-label="currentGroup.label">
      <button type="button" data-mobile-back class="mobile-nav-back" @click="goBack"><ArrowLeft :size="20" aria-hidden="true" /> Kembali</button>
      <h2 class="mobile-nav-subtitle">{{ currentGroup.label }}</h2>
      <section v-for="column in currentGroup.columns" :key="column.title" class="mobile-nav-subsection">
       <h3>{{ column.title }}</h3>
       <a v-for="entry in column.items" :key="entry.title" :href="entry.href" :target="entry.external ? '_blank' : undefined" :rel="entry.external ? 'noopener noreferrer' : undefined" class="mobile-nav-sub-link" @click="navigate($event, entry.href, entry.external)">
        <span><strong>{{ entry.title }}</strong><small>{{ entry.description }}</small></span>
        <ArrowUpRight v-if="entry.external" :size="22" :stroke-width="1.6" aria-hidden="true" /><ArrowRight v-else :size="22" :stroke-width="1.6" aria-hidden="true" />
       </a>
      </section>
      <section class="mobile-nav-subsection">
       <h3>Akses cepat</h3>
       <a v-for="entry in currentGroup.featured" :key="entry.title" :href="entry.href" class="mobile-nav-sub-link" @click="navigate($event, entry.href)"><span><strong>{{ entry.title }}</strong><small>{{ entry.description }}</small></span><ArrowRight :size="22" :stroke-width="1.6" aria-hidden="true" /></a>
      </section>
     </nav>
    </div>
   </div>
  </Transition>
 </Teleport>
</template>

<style>
.mobile-nav-overlay{position:fixed;inset:0;z-index:250;display:flex;flex-direction:column;width:100%;height:100vh;height:100dvh;background:var(--bg);color:var(--text);isolation:isolate;overflow:hidden;font-family:Inter,Arial,sans-serif}
.mobile-nav-header{flex-shrink:0;display:flex;align-items:center;gap:10px;padding:calc(14px + env(safe-area-inset-top,0px)) max(20px,env(safe-area-inset-right,0px)) 14px max(20px,env(safe-area-inset-left,0px));background:var(--surface);border-bottom:1px solid var(--border)}
.mobile-nav-brand,.mobile-nav-close{width:56px;height:56px;flex-shrink:0;border-radius:50%;display:grid;place-items:center}.mobile-nav-brand{margin-right:auto;background:var(--soft);color:var(--primary);border:1px solid var(--border);padding:11px}.mobile-nav-brand img{width:100%;height:100%;object-fit:contain}.mobile-nav-close{background:var(--bg);color:var(--text);border:1px solid var(--border)}
.mobile-nav-cta{display:flex;align-items:center;justify-content:center;gap:8px;padding:15px 19px;border-radius:100px;background:var(--soft);color:var(--primary);font-size:14px;font-weight:600;white-space:nowrap;min-height:56px}.mobile-nav-close:hover,.mobile-nav-cta:hover{filter:brightness(.95)}
.mobile-nav-scroll{flex:1;min-height:0;overflow-y:auto;overflow-x:hidden;overscroll-behavior:contain;scrollbar-width:thin}.mobile-nav-screen{display:flex;flex-direction:column;min-height:100%;width:min(720px,100%);margin-inline:auto;padding:clamp(26px,5vh,46px) max(26px,env(safe-area-inset-right,0px)) calc(28px + env(safe-area-inset-bottom,0px)) max(26px,env(safe-area-inset-left,0px));gap:32px}
.mobile-nav-main-links{display:flex;flex-direction:column;gap:4px}.mobile-nav-main-link{display:flex;width:100%;align-items:center;justify-content:space-between;gap:15px;text-align:left;border:0;background:none;color:var(--text);font-size:clamp(29px,6.9vw,49px);font-weight:400;letter-spacing:-.045em;line-height:1.35;padding:9px 0;min-height:54px}.mobile-nav-main-link svg{flex-shrink:0;color:var(--primary)}.mobile-nav-main-link:hover{color:var(--primary)}
.mobile-nav-secondary{margin-top:auto;padding-top:16px}.mobile-nav-secondary>a{display:flex;justify-content:space-between;align-items:center;gap:16px;border-top:1px solid var(--border);padding:15px 0;color:var(--muted);font-size:16px;line-height:1.5}.mobile-nav-secondary>a:hover{color:var(--primary)}.mobile-nav-secondary>a svg{flex-shrink:0}.mobile-nav-disclaimer{font-size:11px;color:var(--muted);margin-top:15px}
.mobile-nav-subscreen{gap:24px}.mobile-nav-back{align-self:flex-start;display:flex;align-items:center;gap:9px;border:0;background:none;padding:5px 0;color:var(--primary);font-size:15px;font-weight:600;min-height:44px}.mobile-nav-subtitle{font-family:Inter,Arial,sans-serif;font-size:clamp(34px,8vw,54px);line-height:1.2;font-weight:400;letter-spacing:-.045em;margin:0}.mobile-nav-subsection h3{font-family:Inter,Arial,sans-serif;font-size:12px;letter-spacing:1px;text-transform:uppercase;color:var(--muted);font-weight:600;margin:0 0 10px}.mobile-nav-sub-link{display:flex;align-items:center;justify-content:space-between;gap:15px;border-top:1px solid var(--border);padding:16px 0;color:var(--text)}.mobile-nav-sub-link>span{display:flex;flex-direction:column;gap:5px;min-width:0}.mobile-nav-sub-link strong{font-size:18px;line-height:1.45;font-weight:500}.mobile-nav-sub-link small{font-size:13px;color:var(--muted);line-height:1.65}.mobile-nav-sub-link svg{flex-shrink:0;color:var(--primary)}.mobile-nav-sub-link:hover strong{color:var(--primary)}
.mobile-nav-forward,.mobile-nav-direction-forward{animation:mobile-nav-forward .24s ease-out both}.mobile-nav-direction-back{animation:mobile-nav-backward .24s ease-out both}.mobile-nav-overlay-enter-active,.mobile-nav-overlay-leave-active{transition:opacity .23s ease,transform .23s ease}.mobile-nav-overlay-enter-from,.mobile-nav-overlay-leave-to{opacity:0;transform:translateY(-12px)}.mobile-nav-overlay-leave-active{pointer-events:none}
@keyframes mobile-nav-forward{from{opacity:0;transform:translateX(22px)}to{opacity:1;transform:translateX(0)}}@keyframes mobile-nav-backward{from{opacity:0;transform:translateX(-22px)}to{opacity:1;transform:translateX(0)}}
@media(max-width:360px){.mobile-nav-header{gap:8px;padding-inline:14px}.mobile-nav-brand,.mobile-nav-close{width:48px;height:48px}.mobile-nav-cta{min-height:48px;padding:12px 14px;font-size:13px}.mobile-nav-screen{padding-inline:20px;gap:24px}.mobile-nav-main-link{font-size:28px;padding:7px 0}.mobile-nav-secondary>a{font-size:14px}}
@media(min-width:1081px){.mobile-nav-overlay{display:none}}
@media(prefers-reduced-motion:reduce){.mobile-nav-overlay-enter-active,.mobile-nav-overlay-leave-active{transition:none!important}.mobile-nav-forward,.mobile-nav-direction-forward,.mobile-nav-direction-back{animation:none!important}}
</style>
