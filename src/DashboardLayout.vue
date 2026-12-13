<script setup lang="ts">
import { computed, ref, watch, onMounted, onUnmounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Building2, LayoutDashboard, FileText, MessageSquare, Users, House, Network, Map, Wallet, HardHat, Store, Newspaper, CalendarDays, Images, ChartNoAxesCombined, ClipboardList, ShieldCheck, Settings, Bell, UserRound, Menu, X, ChevronDown, ChevronRight, LogOut, ExternalLink, History, FolderOpen, ListOrdered, KeyRound, Plug, Bot, ArrowLeft, LoaderCircle, AlertCircle } from 'lucide-vue-next'
import { useAuthStore } from './auth'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const mobileOpen = ref(false)
const accountOpen = ref(false)
const logoutBusy = ref(false)
const failure = ref('')

const workspaces = computed(() => [
  { path: '/app', label: 'Dashboard Warga', permission: 'citizen.access', icon: House },
  { path: '/admin', label: 'Panel Administrasi', permission: 'admin.access', icon: LayoutDashboard },
  { path: '/community', label: 'Dashboard RT/RW', permission: 'community.access', icon: Network },
  { path: '/executive', label: 'Dashboard Eksekutif', permission: 'executive.access', icon: ChartNoAxesCombined }
].filter(item => auth.hasPermission(item.permission)))

const workspace = computed(() => route.path.startsWith('/admin') ? 'admin' : route.path.startsWith('/executive') ? 'executive' : route.path.startsWith('/community') ? 'community' : 'app')
const workspaceLabel = computed(() => workspaces.value.find(w => w.path === `/${workspace.value}`)?.label || 'Dashboard')

const citizenNavigation = [
  { title: 'RUANG WARGA', items: [
    { label: 'Ringkasan', path: '/app', icon: LayoutDashboard, permissions: ['citizen.access'] },
    { label: 'Pelayanan', path: '/app/layanan', icon: FileText, permissions: ['citizen.access'] },
    { label: 'Riwayat permohonan', path: '/app/riwayat', icon: History, permissions: ['citizen.access'] },
    { label: 'Pengaduan', path: '/app/pengaduan', icon: MessageSquare, permissions: ['citizen.access'] },
    { label: 'Dokumen saya', path: '/app/dokumen', icon: FolderOpen, permissions: ['citizen.access'] },
    { label: 'Notifikasi', path: '/app/notifikasi', icon: Bell, permissions: ['citizen.access'] }
  ] },
  { title: 'AKUN', items: [
    { label: 'Profil saya', path: '/app/profil', icon: UserRound, permissions: ['citizen.access'] },
    { label: 'Pengaturan', path: '/app/settings', icon: Settings, permissions: ['citizen.access'] }
  ] }
]

const adminNavigation = [
  { title: 'OVERVIEW', items: [
    { label: 'Ringkasan', path: '/admin', icon: LayoutDashboard, permissions: ['admin.access'] },
    { label: 'Analitik', path: '/admin/analitik', icon: ChartNoAxesCombined, permissions: ['reports.read'] },
    { label: 'Laporan', path: '/admin/laporan', icon: ClipboardList, permissions: ['reports.read'] },
    { label: 'Laporan RT/RW', path: '/admin/laporan-rt-rw', icon: FileText, permissions: ['community.reports.review'] }
  ] },
  { title: 'ADMINISTRASI WILAYAH', items: [
    { label: 'Data penduduk', path: '/admin/penduduk', icon: Users, permissions: ['population.read','population.manage'] },
    { label: 'Kartu keluarga', path: '/admin/keluarga', icon: House, permissions: ['population.read','population.manage'] },
    { label: 'RT dan RW', path: '/admin/rt-rw', icon: Network, permissions: ['neighborhoods.manage'] },
    { label: 'Pelayanan', path: '/admin/layanan', icon: FileText, permissions: ['services.read','services.manage','services.verify','services.approve'] },
    { label: 'Katalog pelayanan', path: '/admin/katalog-layanan', icon: ClipboardList, permissions: ['services.manage'] },
    { label: 'Template surat', path: '/admin/template-surat', icon: FileText, permissions: ['services.manage'] },
    { label: 'Pengaduan', path: '/admin/pengaduan', icon: MessageSquare, permissions: ['complaints.read','complaints.manage'] },
    { label: 'Antrean', path: '/admin/antrean', icon: ListOrdered, permissions: ['services.read'] }
  ] },
  { title: 'SMART GOVERNANCE', items: [
    { label: 'Peta wilayah', path: '/admin/peta', icon: Map, permissions: ['gis.manage'] },
    { label: 'Fasilitas publik', path: '/admin/fasilitas-publik', icon: Map, permissions: ['gis.manage'] },
    { label: 'Anggaran', path: '/admin/anggaran', icon: Wallet, permissions: ['budgets.manage'] },
    { label: 'Pembangunan', path: '/admin/pembangunan', icon: HardHat, permissions: ['projects.manage'] },
    { label: 'UMKM', path: '/admin/umkm', icon: Store, permissions: ['businesses.manage'] }
  ] },
  { title: 'MANAJEMEN KONTEN', items: [
    { label: 'Berita dan konten', path: '/admin/berita', icon: Newspaper, permissions: ['cms.manage','cms.publish'] },
    { label: 'Agenda', path: '/admin/agenda', icon: CalendarDays, permissions: ['cms.manage','cms.publish'] },
    { label: 'Media library', path: '/admin/media', icon: Images, permissions: ['cms.manage'] }
  ] },
  { title: 'SISTEM DAN KEAMANAN', items: [
    { label: 'Pengguna', path: '/admin/users', icon: Users, permissions: ['users.read','users.manage'] },
    { label: 'Role dan permission', path: '/admin/roles', icon: KeyRound, permissions: ['roles.manage'] },
    { label: 'Audit trail', path: '/admin/audit', icon: ShieldCheck, permissions: ['audit.read'] },
    { label: 'Integrasi', path: '/admin/integrasi', icon: Plug, permissions: ['integrations.manage'] },
    { label: 'PAM AI', path: '/admin/ai', icon: Bot, permissions: ['ai.manage'] },
    { label: 'Pengaturan sistem', path: '/admin/settings', icon: Settings, permissions: ['settings.manage'] }
  ] }
]

const communityNavigation = [{ title: 'RT DAN RW', items: [
  { label: 'Ringkasan wilayah', path: '/community', icon: LayoutDashboard, permissions: ['community.access'] },
  { label: 'Kegiatan lingkungan', path: '/community/kegiatan', icon: CalendarDays, permissions: ['community.activities.manage'] },
  { label: 'Laporan bulanan', path: '/community/laporan', icon: ClipboardList, permissions: ['community.reports.submit'] }
] }]
const executiveNavigation = [{ title: 'MONITORING EKSEKUTIF', items: [
  { label: 'Ringkasan kinerja', path: '/executive', icon: ChartNoAxesCombined, permissions: ['executive.access'] },
  { label: 'Persetujuan permohonan', path: '/executive/persetujuan', icon: ShieldCheck, permissions: ['services.approve'] },
  { label: 'Laporan RT/RW', path: '/executive/laporan-rt-rw', icon: ClipboardList, permissions: ['community.reports.review'] }
] }]

const navigation = computed(() => {
  const groups = workspace.value === 'admin' ? adminNavigation : workspace.value === 'community' ? communityNavigation : workspace.value === 'executive' ? executiveNavigation : citizenNavigation
  return groups.map(g => ({ ...g, items: g.items.filter(item => item.permissions.some(p => auth.hasPermission(p))) })).filter(g => g.items.length)
})
const currentTitle = computed(() => typeof route.meta.title === 'string' ? route.meta.title : workspaceLabel.value)
const initials = computed(() => auth.displayName.trim().split(/\s+/).slice(0,2).map(word => word[0]?.toUpperCase()).join('') || 'PD')
const workspacePermission = computed(() => workspace.value === 'admin' ? 'admin.access' : workspace.value === 'executive' ? 'executive.access' : workspace.value === 'community' ? 'community.access' : 'citizen.access')
const routePermissions = computed(() => Array.isArray(route.meta.permissions) ? route.meta.permissions.filter((p): p is string => typeof p === 'string') : [])
const canView = computed(() => auth.authorized && !auth.recoveryMode && auth.hasPermission(workspacePermission.value) && (!routePermissions.value.length || routePermissions.value.some(p => auth.hasPermission(p))))

function isActive(path: string) {
  if (['/app','/admin','/community','/executive'].includes(path)) return route.path === path
  return route.path === path || route.path.startsWith(`${path}/`)
}
async function logout() {
  logoutBusy.value = true
  failure.value = ''
  try { await auth.signOut(); await router.replace('/login') }
  catch(e) { failure.value = e instanceof Error ? e.message : 'Logout gagal.' }
  finally { logoutBusy.value = false }
}
async function retryAccess() {
  await auth.refreshAccess()
  if (auth.recoveryMode) await router.replace('/reset-password')
  else if (auth.needsMfa && workspace.value !== 'app') await router.replace('/mfa')
}
function closeMenus() { mobileOpen.value = false; accountOpen.value = false }
function onKeydown(event: KeyboardEvent) { if (event.key === 'Escape') closeMenus() }
watch(() => route.fullPath, closeMenus)
watch(() => auth.authenticated, value => { if (auth.initialized && !value) void router.replace('/login') })
watch(() => auth.recoveryMode, value => { if (value) void router.replace('/reset-password') })
onMounted(() => window.addEventListener('keydown', onKeydown))
onUnmounted(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <div class="pd-dashboard">
    <a class="pd-skip" href="#pd-dashboard-main">Lewati navigasi</a>
    <button v-if="mobileOpen" class="pd-mobile-overlay" aria-label="Tutup navigasi" @click="mobileOpen = false"></button>
    <aside class="pd-sidebar" :class="{ 'is-open': mobileOpen }" aria-label="Navigasi dashboard">
      <div class="pd-sidebar-header">
        <RouterLink to="/" class="pd-sidebar-brand"><span class="pd-sidebar-logo"><Building2 :size="21" /></span><span><strong>Pamulang Digital</strong><small>Smart Kelurahan</small></span></RouterLink>
        <button class="pd-icon-button pd-mobile-close" aria-label="Tutup menu" @click="mobileOpen = false"><X :size="20"/></button>
      </div>
      <div class="pd-workspace-label"><span class="pd-workspace-dot"></span><span>{{ workspaceLabel }}</span></div>
      <nav class="pd-sidebar-navigation">
        <section v-for="group in navigation" :key="group.title" class="pd-nav-group">
          <h2>{{ group.title }}</h2>
          <RouterLink v-for="item in group.items" :key="item.path" :to="item.path" class="pd-nav-link" :class="{ 'is-active': isActive(item.path) }" :aria-current="isActive(item.path) ? 'page' : undefined">
            <component :is="item.icon" :size="18"/><span>{{ item.label }}</span><ChevronRight v-if="isActive(item.path)" :size="14" class="pd-nav-chevron"/>
          </RouterLink>
        </section>
      </nav>
      <div class="pd-sidebar-bottom">
        <RouterLink to="/" class="pd-nav-link"><ExternalLink :size="18"/><span>Portal publik</span></RouterLink>
        <button class="pd-nav-link pd-logout" :disabled="logoutBusy" @click="logout"><LogOut :size="18"/><span>{{ logoutBusy ? 'Keluar...' : 'Keluar dari akun' }}</span></button>
        <div class="pd-sidebar-caption">Pamulang Digital<br/><span>Lingkungan demonstrasi</span></div>
      </div>
    </aside>
    <div class="pd-dashboard-body">
      <header class="pd-dashboard-header">
        <div class="pd-header-left">
          <button class="pd-icon-button pd-mobile-menu" aria-label="Buka navigasi" :aria-expanded="mobileOpen" @click="mobileOpen = true"><Menu :size="23"/></button>
          <div class="pd-breadcrumb"><span>{{ workspaceLabel }}</span><ChevronRight :size="14"/><strong>{{ currentTitle }}</strong></div>
        </div>
        <div class="pd-header-actions">
          <RouterLink v-if="auth.hasPermission('citizen.access')" to="/app/notifikasi" class="pd-icon-button" aria-label="Notifikasi"><Bell :size="20"/></RouterLink>
          <div class="pd-account-menu">
            <button class="pd-account-trigger" :aria-expanded="accountOpen" aria-label="Menu akun" @click="accountOpen = !accountOpen"><span class="pd-avatar">{{ initials }}</span><span class="pd-account-name"><strong>{{ auth.displayName }}</strong><small>{{ auth.roleLabels[0] || 'Pengguna' }}</small></span><ChevronDown :size="16"/></button>
            <div v-if="accountOpen" class="pd-account-popover">
              <div class="pd-account-info"><strong>{{ auth.displayName }}</strong><small>{{ auth.roleLabels.join(', ') || 'Akses belum tersedia' }}</small></div>
              <div v-if="workspaces.length" class="pd-account-workspaces"><span class="pd-menu-label">RUANG KERJA</span><RouterLink v-for="item in workspaces" :key="item.path" :to="item.path" class="pd-account-option"><component :is="item.icon" :size="17"/>{{ item.label }}</RouterLink></div>
              <RouterLink to="/" class="pd-account-option"><ArrowLeft :size="17"/>Portal publik</RouterLink>
              <button class="pd-account-option pd-logout" :disabled="logoutBusy" @click="logout"><LogOut :size="17"/>Keluar dari akun</button>
            </div>
          </div>
        </div>
      </header>
      <main id="pd-dashboard-main" class="pd-dashboard-main" tabindex="-1">
        <div class="pd-demo-notice"><ShieldCheck :size="17"/><div><strong>Mode demonstrasi.</strong> Gunakan data sintetis. Portal ini bukan sistem pelayanan resmi pemerintah.</div></div>
        <div v-if="failure" class="pd-dashboard-error" role="alert"><AlertCircle :size="19"/>{{ failure }}</div>
        <div v-if="auth.accessLoading || !auth.initialized" class="pd-dashboard-empty" role="status"><LoaderCircle class="pd-dashboard-spinner" :size="30"/><h2>Memeriksa hak akses</h2><p>Dashboard akan ditampilkan setelah otorisasi selesai.</p></div>
        <div v-else-if="!canView" class="pd-dashboard-empty"><ShieldCheck :size="34"/><h2>Akses belum tersedia</h2><p>{{ auth.error || 'Akun ini tidak memiliki kewenangan untuk membuka halaman tersebut.' }}</p><button class="pd-dashboard-button" @click="retryAccess">Periksa kembali</button><RouterLink v-if="auth.needsMfa" to="/mfa" class="pd-dashboard-button">Verifikasi MFA</RouterLink><RouterLink v-else-if="auth.authorized && auth.defaultRoute !== route.path" :to="auth.defaultRoute" class="pd-dashboard-button">Kembali ke dashboard</RouterLink></div>
        <RouterView v-else/>
      </main>
      <footer class="pd-dashboard-footer"><span>Pamulang Digital Â· Lingkungan simulasi</span><RouterLink to="/privasi">Kebijakan privasi</RouterLink></footer>
    </div>
  </div>
</template>

<style scoped>
.pd-dashboard{--pd-green:#047857;--pd-green-soft:var(--soft,#ecfdf5);display:grid;grid-template-columns:262px minmax(0,1fr);min-height:100dvh;background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f);font-family:inherit}.pd-sidebar{height:100dvh;position:sticky;top:0;display:flex;flex-direction:column;background:var(--surface,#fff);border-right:1px solid var(--border,#e5e5ea);z-index:30;min-width:0}.pd-sidebar-header{display:flex;align-items:center;justify-content:space-between;padding:23px 18px 17px}.pd-sidebar-brand{display:flex;align-items:center;gap:11px;text-decoration:none;color:inherit;min-width:0}.pd-sidebar-brand strong{display:block;font-size:15px;font-weight:700;letter-spacing:-.03em}.pd-sidebar-brand small{display:block;color:var(--muted,#68686d);font-size:11px;margin-top:3px}.pd-sidebar-logo{display:grid;place-items:center;border-radius:12px;background:#047857;color:white;width:40px;height:40px;flex-shrink:0}.pd-workspace-label{display:flex;align-items:center;gap:9px;margin:0 15px 13px;padding:12px;background:var(--bg,#f5f5f7);border:1px solid var(--border,#e5e5ea);border-radius:12px;font-size:12px;font-weight:600;line-height:1.4}.pd-workspace-dot{width:8px;height:8px;border-radius:50%;background:#10b981;flex-shrink:0}.pd-sidebar-navigation{overflow-y:auto;flex:1;min-height:0;padding:3px 12px 16px;scrollbar-width:thin}.pd-nav-group{margin:0 0 22px}.pd-nav-group h2{font-size:10px;letter-spacing:.075em;font-weight:700;color:var(--muted,#68686d);margin:10px 11px}.pd-nav-link{min-height:42px;display:flex;align-items:center;gap:11px;width:100%;padding:10px 11px;border:0;background:transparent;border-radius:10px;font:inherit;font-size:13px;font-weight:500;text-decoration:none;color:var(--muted,#68686d);text-align:left;cursor:pointer;box-sizing:border-box}.pd-nav-link svg{flex-shrink:0;stroke-width:1.7}.pd-nav-link:hover{background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f)}.pd-nav-link.is-active{background:var(--pd-green-soft);color:var(--primary,#047857);font-weight:600}.pd-nav-link span{flex:1;min-width:0}.pd-nav-chevron{margin-left:auto}.pd-sidebar-bottom{padding:10px 12px 16px;border-top:1px solid var(--border,#e5e5ea)}.pd-sidebar-caption{margin:12px 11px 0;font-size:11px;font-weight:600;line-height:1.6;color:var(--muted,#68686d)}.pd-sidebar-caption span{font-weight:400}.pd-logout{color:#b91c1c!important}.pd-dashboard-body{display:flex;flex-direction:column;min-width:0;min-height:100dvh}.pd-dashboard-header{position:sticky;top:0;z-index:20;display:flex;align-items:center;justify-content:space-between;min-height:72px;padding:12px clamp(18px,3vw,36px);gap:16px;background:var(--surface,#fff);border-bottom:1px solid var(--border,#e5e5ea)}.pd-header-left,.pd-header-actions,.pd-breadcrumb{display:flex;align-items:center;gap:12px;min-width:0}.pd-header-actions{flex-shrink:0}.pd-breadcrumb{font-size:12px;color:var(--muted,#68686d);flex-wrap:wrap;gap:8px}.pd-breadcrumb strong{color:var(--text,#1d1d1f);font-weight:600}.pd-icon-button{display:grid;place-items:center;min-width:42px;height:42px;padding:8px;border:1px solid var(--border,#e5e5ea);background:var(--surface,#fff);border-radius:11px;color:var(--text,#1d1d1f);cursor:pointer;text-decoration:none}.pd-icon-button:hover{background:var(--bg,#f5f5f7)}.pd-account-menu{position:relative}.pd-account-trigger{display:flex;align-items:center;gap:10px;border:0;background:transparent;color:inherit;padding:4px 0;font:inherit;cursor:pointer;text-align:left}.pd-avatar{display:grid;place-items:center;width:38px;height:38px;background:var(--pd-green-soft);color:var(--primary,#047857);border-radius:50%;font-size:13px;font-weight:700}.pd-account-name{display:grid;gap:3px;max-width:155px}.pd-account-name strong{font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.pd-account-name small{font-size:11px;color:var(--muted,#68686d)}.pd-account-popover{position:absolute;right:0;top:calc(100% + 13px);width:260px;max-width:calc(100vw - 32px);padding:8px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:15px;box-shadow:0 12px 40px #00000018}.pd-account-info{display:grid;gap:5px;padding:12px;border-bottom:1px solid var(--border,#e5e5ea);overflow-wrap:anywhere}.pd-account-info strong{font-size:14px}.pd-account-info small{font-size:11px;color:var(--muted,#68686d)}.pd-account-workspaces{padding:8px 0;border-bottom:1px solid var(--border,#e5e5ea)}.pd-menu-label{display:block;padding:5px 10px;font-size:10px;font-weight:700;color:var(--muted,#68686d);letter-spacing:.05em}.pd-account-option{display:flex;align-items:center;gap:10px;width:100%;min-height:42px;padding:10px;border:0;background:transparent;border-radius:9px;color:inherit;text-decoration:none;font:inherit;font-size:12px;cursor:pointer;text-align:left}.pd-account-option:hover{background:var(--bg,#f5f5f7)}.pd-dashboard-main{width:100%;max-width:1600px;margin:0 auto;flex:1;min-width:0;padding:clamp(18px,3vw,36px);box-sizing:border-box}.pd-demo-notice{display:flex;align-items:flex-start;gap:10px;padding:12px 15px;border-radius:12px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);color:var(--muted,#68686d);font-size:12px;line-height:1.6;margin-bottom:26px}.pd-demo-notice svg{flex-shrink:0;color:var(--primary,#047857);margin-top:1px}.pd-demo-notice strong{color:var(--text,#1d1d1f)}.pd-dashboard-error{display:flex;align-items:center;gap:10px;background:#fee2e2;color:#991b1b;padding:12px 15px;border-radius:12px;margin-bottom:18px;font-size:13px}.pd-dashboard-empty{display:grid;justify-items:center;gap:14px;padding:64px 24px;border:1px solid var(--border,#e5e5ea);border-radius:18px;background:var(--surface,#fff);text-align:center}.pd-dashboard-empty h2{font-size:23px;letter-spacing:-.03em;margin:0}.pd-dashboard-empty p{font-size:14px;line-height:1.7;color:var(--muted,#68686d);margin:0;max-width:440px}.pd-dashboard-button{display:inline-flex;align-items:center;justify-content:center;min-height:44px;padding:12px 20px;background:#047857;color:white;border:0;border-radius:11px;font:inherit;font-size:13px;font-weight:600;cursor:pointer;text-decoration:none}.pd-dashboard-footer{display:flex;justify-content:space-between;gap:12px;flex-wrap:wrap;padding:20px clamp(18px,3vw,36px);font-size:11px;color:var(--muted,#68686d);border-top:1px solid var(--border,#e5e5ea)}.pd-dashboard-footer a{color:inherit}.pd-mobile-menu,.pd-mobile-close,.pd-mobile-overlay{display:none}.pd-dashboard-spinner{animation:pd-spin 1s linear infinite}@keyframes pd-spin{to{transform:rotate(360deg)}}.pd-skip{position:fixed;top:8px;left:8px;z-index:100;background:#047857;color:white;padding:12px;border-radius:8px;transform:translateY(-160%)}.pd-skip:focus{transform:translateY(0)}.pd-dashboard button:focus-visible,.pd-dashboard a:focus-visible{outline:2px solid #10b981;outline-offset:3px}.pd-dashboard button:disabled{opacity:.5;cursor:not-allowed}@media(max-width:1024px){.pd-dashboard{grid-template-columns:minmax(0,1fr)}.pd-sidebar{position:fixed;top:0;bottom:0;left:0;width:min(285px,86vw);transform:translateX(-105%);visibility:hidden;transition:transform .2s,visibility .2s;z-index:60}.pd-sidebar.is-open{transform:translateX(0);visibility:visible}.pd-mobile-menu,.pd-mobile-close{display:grid}.pd-mobile-overlay{display:block;position:fixed;inset:0;background:#00000066;border:0;z-index:50}}@media(max-width:600px){.pd-dashboard-header{gap:8px;min-height:64px;padding:10px 14px}.pd-header-actions,.pd-header-left{gap:8px}.pd-breadcrumb>span,.pd-breadcrumb>svg,.pd-account-name{display:none}.pd-breadcrumb strong{font-size:12px;overflow-wrap:anywhere}.pd-account-trigger{gap:5px}.pd-dashboard-main{padding:16px}.pd-demo-notice{font-size:11px;margin-bottom:20px}.pd-dashboard-footer{padding:16px}.pd-avatar{width:36px;height:36px}}@media(prefers-reduced-motion:reduce){.pd-dashboard-spinner{animation:none}.pd-sidebar{transition:none}}
</style>
