import { defineComponent, h } from 'vue'
import { createRouter, createWebHistory, useRoute, RouterLink, type RouteRecordRaw } from 'vue-router'
import type { Pinia } from 'pinia'
import { useAuthStore } from './auth'

const LandingPage = () => import('./LandingPage.vue')
const AuthPage = () => import('./AuthPage.vue')
const DashboardLayout = () => import('./DashboardLayout.vue')
const CitizenDashboard = () => import('./CitizenDashboard.vue')
const AdminDashboard = () => import('./AdminDashboard.vue')
const AnalyticsDashboard = () => import('./AnalyticsDashboard.vue')
const UserManagement = () => import('./UserManagement.vue')
const RolePermissions = () => import('./RolePermissions.vue')
const NeighborhoodManagement = () => import('./NeighborhoodManagement.vue')
const PopulationImport = () => import('./PopulationImport.vue')
const PublicDetail = () => import('./PublicDetail.vue')
const ServiceTracking = () => import('./ServiceTracking.vue')
const DocumentVerification = () => import('./DocumentVerification.vue')
const PamAssistant = () => import('./PamAssistant.vue')
const IntegrationCenter = () => import('./IntegrationCenter.vue')
const CommunityActivities = () => import('./CommunityActivities.vue')
const CommunityReports = () => import('./CommunityReports.vue')
import { adminModules } from './adminModules'

// Temporary route boundary until each administrative module is implemented.
const PendingModule = defineComponent({
  name: 'PendingModule',
  setup() {
    const route = useRoute()
    return () => h('section', { class: 'pd-route-state' }, [
      h('h1', String(route.meta.title || 'Dashboard')),
      h('p', 'Antarmuka modul ini sedang dalam pengembangan. Belum ada operasi administratif yang diaktifkan pada halaman ini.')
    ])
  }
})

const ForbiddenPage = defineComponent({
  name: 'ForbiddenPage',
  setup() {
    const auth = useAuthStore()
    return () => h('main', { style: { minHeight: '100dvh', display: 'grid', placeItems: 'center', padding: '24px', background: 'var(--bg,#f5f5f7)' } }, [
      h('section', { style: { maxWidth: '480px', padding: '32px', borderRadius: '20px', background: 'var(--surface,#fff)', color: 'var(--text,#1d1d1f)', border: '1px solid var(--border,#e5e5ea)' } }, [
        h('small', { style: { color: '#047857', fontWeight: '700' } }, 'PAMULANG DIGITAL | 403'),
        h('h1', { style: { margin: '16px 0', fontSize: '30px' } }, 'Akses tidak tersedia.'),
        h('p', { style: { lineHeight: '1.7', marginBottom: '24px' } }, 'Akun Anda belum memiliki kewenangan untuk membuka halaman ini. Hubungi pengelola apabila akses seharusnya tersedia.'),
        h(RouterLink, { to: auth.authorized && auth.defaultRoute !== '/forbidden' ? auth.defaultRoute : '/' }, { default: () => 'Kembali ke halaman utama' })
      ])
    ])
  }
})

const PrivacyPage = defineComponent({
  name: 'PrivacyPage',
  setup() {
    return () => h('main', { style: { maxWidth: '760px', margin: '0 auto', padding: '48px 24px', lineHeight: '1.8' } }, [
      h(RouterLink, { to: '/' }, { default: () => 'Kembali ke portal publik' }),
      h('h1', { style: { fontSize: '32px', margin: '24px 0' } }, 'Informasi privasi demonstrasi'),
      h('p', 'Pamulang Digital merupakan prototipe layanan digital dan bukan sistem resmi pemerintah.'),
      h('h2', { style: { marginTop: '24px' } }, 'Data pengujian'),
      h('p', 'Gunakan akun dan data sintetis. Jangan memasukkan NIK, nomor KK, dokumen identitas, alamat pribadi, atau data warga sebenarnya.'),
      h('h2', { style: { marginTop: '24px' } }, 'Akses dan penyimpanan'),
      h('p', 'Jika backend dikonfigurasi, akun, permohonan, dan pengaduan pengujian disimpan dalam database proyek. Akses dirancang berdasarkan kepemilikan, role, dan cakupan wilayah.'),
      h('h2', { style: { marginTop: '24px' } }, 'Batas penggunaan'),
      h('p', 'Kebijakan retensi, penghapusan data, penanggung jawab pemrosesan, dan prosedur perlindungan data resmi masih memerlukan persetujuan sebelum penggunaan produksi.')
    ])
  }
})

function citizen(path: string, name: string, title: string, permissions: string[] = ['citizen.access']): RouteRecordRaw {
  return { path, name, component: CitizenDashboard, meta: { title, permissions } }
}
function admin(path: string, title: string, permissions: string[]): RouteRecordRaw {
  return { path, name: `admin-${path || 'home'}`, component: path === 'integrasi' ? IntegrationCenter : path === 'users' ? UserManagement : path === 'roles' ? RolePermissions : path === 'rt-rw' ? NeighborhoodManagement : ['', 'analitik', 'laporan'].includes(path) ? AnalyticsDashboard : Object.prototype.hasOwnProperty.call(adminModules, path) ? AdminDashboard : PendingModule, meta: { title, permissions } }
}

const routes: RouteRecordRaw[] = [
  { path: '/', name: 'home', component: LandingPage, meta: { title: 'Portal publik' } },
  { path: '/privasi', name: 'privacy', component: PrivacyPage, meta: { title: 'Informasi privasi' } },
  { path: '/login', name: 'login', component: AuthPage, meta: { guestOnly: true, title: 'Masuk' } },
  { path: '/register', name: 'register', component: AuthPage, meta: { guestOnly: true, title: 'Daftar' } },
  { path: '/forgot-password', name: 'forgot-password', component: AuthPage, meta: { guestOnly: true, title: 'Pemulihan akun' } },
  { path: '/reset-password', name: 'reset-password', component: AuthPage, meta: { title: 'Reset kata sandi' } },
  { path: '/mfa', name: 'mfa', component: AuthPage, meta: { requiresAuth: true, title: 'Autentikasi dua faktor' } },
  { path: '/forbidden', name: 'forbidden', component: ForbiddenPage, meta: { title: 'Akses ditolak' } },
  { path: '/app', component: DashboardLayout, meta: { requiresAuth: true, workspacePermission: 'citizen.access' }, children: [
    citizen('', 'citizen-home', 'Ringkasan'),
    citizen('layanan', 'citizen-services', 'Pelayanan'),
    citizen('layanan/baru', 'citizen-new-service', 'Ajukan pelayanan', ['services.submit']),
    citizen('layanan/:id', 'citizen-service-detail', 'Detail permohonan'),
    citizen('riwayat', 'citizen-history', 'Riwayat permohonan'),
    citizen('pengaduan', 'citizen-complaints', 'Pengaduan'),
    citizen('pengaduan/baru', 'citizen-new-complaint', 'Buat pengaduan', ['complaints.submit']),
    citizen('pengaduan/:id', 'citizen-complaint-detail', 'Detail pengaduan'),
    citizen('dokumen', 'citizen-documents', 'Dokumen saya'),
    citizen('notifikasi', 'citizen-notifications', 'Notifikasi'),
    citizen('profil', 'citizen-profile', 'Profil saya'),
    citizen('settings', 'citizen-settings', 'Pengaturan akun')
  ] },
  { path: '/admin', component: DashboardLayout, meta: { requiresAuth: true, workspacePermission: 'admin.access', staffMfa: true }, children: [
    admin('', 'Ringkasan', ['admin.access']),
    admin('penduduk', 'Data penduduk', ['population.read','population.manage']),
    { path: 'penduduk/impor', name: 'admin-population-import', component: PopulationImport, meta: { title: 'Impor kependudukan', permissions: ['population.manage'] } },
    admin('keluarga', 'Kartu keluarga', ['population.read','population.manage']),
    admin('rt-rw', 'RT dan RW', ['neighborhoods.manage']),
    admin('layanan', 'Pelayanan', ['services.read','services.manage','services.verify','services.approve']),
    admin('katalog-layanan', 'Katalog pelayanan', ['services.manage']),
    admin('template-surat', 'Template surat', ['services.manage']),
    admin('pengaduan', 'Pengaduan', ['complaints.read','complaints.manage']),
    admin('antrean', 'Antrean', ['services.read']),
    admin('peta', 'Peta wilayah', ['gis.manage']),
    admin('fasilitas-publik', 'Fasilitas publik', ['gis.manage']),
    admin('anggaran', 'Anggaran', ['budgets.manage']),
    admin('pembangunan', 'Pembangunan', ['projects.manage']),
    admin('umkm', 'UMKM', ['businesses.manage']),
    admin('berita', 'Berita dan konten', ['cms.manage','cms.publish']),
    admin('agenda', 'Agenda', ['cms.manage','cms.publish']),
    admin('media', 'Media library', ['cms.manage']),
    admin('analitik', 'Analitik', ['reports.read']),
    admin('laporan', 'Laporan', ['reports.read']),
    { path: 'laporan-rt-rw', name: 'admin-community-reports', component: CommunityReports, props: { reviewMode: true }, meta: { title: 'Peninjauan laporan RT/RW', permissions: ['community.reports.review'] } },
    admin('users', 'Pengguna', ['users.read','users.manage']),
    admin('roles', 'Role dan permission', ['roles.manage']),
    admin('audit', 'Audit trail', ['audit.read']),
    admin('integrasi', 'Integrasi', ['integrations.manage']),
    admin('ai', 'PAM AI', ['ai.manage']),
    admin('settings', 'Pengaturan sistem', ['settings.manage'])
  ] },
  { path: '/community', component: DashboardLayout, meta: { requiresAuth: true, workspacePermission: 'community.access', staffMfa: true }, children: [
    { path: '', name: 'community-home', component: AnalyticsDashboard, meta: { title: 'Ringkasan wilayah', permissions: ['community.access'] } },
    { path: 'kegiatan', name: 'community-activities', component: CommunityActivities, meta: { title: 'Kegiatan lingkungan', permissions: ['community.activities.manage'] } },
    { path: 'laporan', name: 'community-reports', component: CommunityReports, meta: { title: 'Laporan bulanan RT/RW', permissions: ['community.reports.submit'] } }
  ] },
  { path: '/executive', component: DashboardLayout, meta: { requiresAuth: true, workspacePermission: 'executive.access', staffMfa: true }, children: [
    { path: '', name: 'executive-home', component: AnalyticsDashboard, meta: { title: 'Ringkasan kinerja', permissions: ['executive.access'] } },
    { path: 'persetujuan', name: 'executive-approvals', component: AdminDashboard, meta: { title: 'Persetujuan permohonan', permissions: ['services.approve'] } },
    { path: 'laporan-rt-rw', name: 'executive-community-reports', component: CommunityReports, props: { reviewMode: true }, meta: { title: 'Peninjauan laporan RT/RW', permissions: ['community.reports.review'] } }
  ] },
  { path: '/layanan/:slug', name: 'public-service-detail', component: PublicDetail, meta: { title: 'Detail pelayanan' } },
  { path: '/berita/:slug', name: 'public-news-detail', component: PublicDetail, meta: { title: 'Detail berita' } },
  { path: '/umkm/:slug', name: 'public-business-detail', component: PublicDetail, meta: { title: 'Detail UMKM' } },
  { path: '/pam-ai', name: 'public-pam-ai', component: PamAssistant, meta: { title: 'PAM AI Assistant' } },
  { path: '/verifikasi/:token', name: 'public-document-verification', component: DocumentVerification, meta: { title: 'Verifikasi dokumen' } },
  { path: '/cek-status', name: 'public-service-tracking', component: ServiceTracking, meta: { title: 'Cek status permohonan', requiresAuth: true, permissions: ['citizen.access'] } },
  { path: '/profil/sejarah', redirect: { path: '/', hash: '#profil' } },
  { path: '/profil/organisasi', redirect: { path: '/', hash: '#pimpinan' } },
  { path: '/umkm', redirect: { path: '/', hash: '#portal-digital', query: { tab: 'businesses' } } },
  // Preserve navigation to existing public sections while standalone pages are built.
  ...['profil','layanan','statistik','peta','berita','agenda','galeri','transparansi','kontak','faq'].map(section => ({ path: `/${section}`, redirect: { path: '/', hash: `#${section}` } })),
  { path: '/pengaduan', redirect: '/app/pengaduan' },
  { path: '/:pathMatch(.*)*', redirect: '/' }
]

export const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes,
  scrollBehavior(to, from, savedPosition) {
    if (savedPosition) return savedPosition
    if (to.hash && to.path === '/') return { el: to.hash, top: 100, behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' }
    return { top: 0 }
  }
})

export function installAuthGuards(pinia: Pinia) {
  router.beforeEach(async to => {
    const auth = useAuthStore(pinia)
    const isAccountRoute = Boolean(to.meta.requiresAuth || to.meta.guestOnly || to.name === 'reset-password' || to.name === 'forbidden')
    if (!isAccountRoute) return true
    await auth.initialize()
    if (auth.recoveryMode && to.name !== 'reset-password') return { name: 'reset-password' }
    if (to.meta.requiresAuth && !auth.authenticated) return { name: 'login', query: to.name === 'mfa' ? {} : { redirect: to.fullPath } }
    if (auth.authenticated && (auth.accessLoading || !auth.authorized)) await auth.refreshAccess()
    if (to.meta.guestOnly && auth.authorized) return auth.defaultRoute
    if (to.meta.requiresAuth && !auth.authorized) return { name: 'forbidden' }
    if (to.meta.staffMfa && auth.access?.aal !== 'aal2') {
      return auth.needsMfa ? { name: 'mfa', query: { redirect: to.fullPath } } : { name: 'forbidden' }
    }
    const workspace = to.meta.workspacePermission
    if (typeof workspace === 'string' && !auth.hasPermission(workspace)) return { name: 'forbidden' }
    const required = Array.isArray(to.meta.permissions) ? to.meta.permissions.filter((p): p is string => typeof p === 'string') : []
    if (required.length && !required.some(p => auth.hasPermission(p))) return { name: 'forbidden' }
    return true
  })
}
