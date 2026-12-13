<script setup lang="ts">
import { computed, ref, watch, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, ArrowRight, Eye, EyeOff, Mail, LockKeyhole, UserRound, ShieldCheck, Building2, CheckCircle2, AlertCircle, LoaderCircle, Fingerprint, KeyRound } from 'lucide-vue-next'
import { useAuthStore } from './auth'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const mode = computed(() => String(route.name || 'login'))
const fullName = ref('')
const email = ref('')
const password = ref('')
const confirmPassword = ref('')
const showPassword = ref(false)
const consent = ref(false)
const busy = ref(false)
const message = ref('')
const failure = ref('')
const code = ref('')
const factorId = ref('')
const qrCode = ref('')
const secret = ref('')
const factors = ref<{ id: string; friendly_name?: string; status: string }[]>([])

const copy = computed(() => {
  switch (mode.value) {
    case 'register': return { label: 'AKUN WARGA', title: 'Buat akun baru.', description: 'Mulai menjelajahi layanan digital dalam lingkungan simulasi.', action: 'Daftar sekarang' }
    case 'forgot-password': return { label: 'PEMULIHAN AKUN', title: 'Lupa kata sandi?', description: 'Masukkan email akun untuk menerima tautan pemulihan.', action: 'Kirim tautan pemulihan' }
    case 'reset-password': return { label: 'KEAMANAN AKUN', title: 'Buat kata sandi baru.', description: 'Gunakan kata sandi yang kuat dan tidak digunakan pada akun lain.', action: 'Perbarui kata sandi' }
    case 'mfa': return { label: 'VERIFIKASI KEAMANAN', title: 'Lindungi akses Anda.', description: 'Akun administratif memerlukan autentikasi dua faktor.', action: 'Verifikasi akses' }
    default: return { label: 'PORTAL WARGA', title: 'Selamat datang kembali.', description: 'Masuk untuk mengakses layanan dan dashboard Pamulang Digital.', action: 'Masuk ke dashboard' }
  }
})
const isPasswordMode = computed(() => ['login','register','reset-password'].includes(mode.value))
const backendUnavailable = computed(() => !auth.backendConfigured)
const canSubmit = computed(() => !busy.value && !backendUnavailable.value && (mode.value !== 'mfa' || Boolean(factorId.value)))
const qrImage = computed(() => /^data:image\/(png|svg\+xml);(?:base64|utf8),/i.test(qrCode.value) ? qrCode.value : '')

async function loadFactors() {
  if (!auth.authorized || !auth.backendConfigured) return
  busy.value = true
  failure.value = ''
  try {
    factors.value = await auth.listMfaFactors()
    factorId.value = factors.value.find(f => f.status === 'verified')?.id || ''
  } catch (e) { failure.value = e instanceof Error ? e.message : 'Gagal memuat faktor autentikasi.' }
  finally { busy.value = false }
}

async function setupMfa() {
  busy.value = true
  failure.value = ''
  try {
    const result = await auth.enrollMfa()
    factorId.value = result.factorId
    qrCode.value = result.qrCode
    secret.value = result.secret
  } catch (e) { failure.value = e instanceof Error ? e.message : 'Gagal mengaktifkan MFA.' }
  finally { busy.value = false }
}

function safeRedirect(): string | undefined {
  const target = route.query.redirect
  if (typeof target !== 'string' || target.length > 2048 || !target.startsWith('/') || target.startsWith('//') || target.includes(String.fromCharCode(92)) || /[\u0000-\u001f\u007f]/.test(target)) return undefined
  try {
    const resolved = router.resolve(target)
    if ((!/^\/(app|admin|community|executive)(\/|$)/.test(resolved.path) && resolved.path !== '/cek-status') || !resolved.meta.requiresAuth || resolved.matched.some(record => record.redirect)) return undefined
    return resolved.fullPath
  } catch { return undefined }
}

async function navigateAfterAuth(destination: string) {
  const redirect = safeRedirect()
  if (destination === '/mfa') return router.replace({path:'/mfa',query:redirect?{redirect}:{}})
  return router.replace(redirect || destination)
}

async function submit() {
  if (!canSubmit.value) return
  failure.value = ''
  message.value = ''
  busy.value = true
  try {
    if (mode.value === 'register') {
      if (!consent.value) throw new Error('Konfirmasi penggunaan lingkungan simulasi terlebih dahulu.')
      if (password.value !== confirmPassword.value) throw new Error('Konfirmasi kata sandi tidak sesuai.')
      const result = await auth.register(fullName.value, email.value, password.value)
      password.value = ''
      confirmPassword.value = ''
      if (result.requiresConfirmation) message.value = 'Jika pendaftaran dapat diproses, periksa email Anda untuk mengonfirmasi akun.'
      else if (auth.authorized) await navigateAfterAuth(auth.defaultRoute)
      else message.value = 'Akun terdaftar. Hak akses belum tersedia. Silakan masuk kembali.'
    } else if (mode.value === 'forgot-password') {
      await auth.requestPasswordReset(email.value)
      message.value = 'Jika email terdaftar, tautan pemulihan akan dikirim. Periksa kotak masuk dan folder spam.'
    } else if (mode.value === 'reset-password') {
      if (password.value !== confirmPassword.value) throw new Error('Konfirmasi kata sandi tidak sesuai.')
      await auth.resetPassword(password.value)
      password.value = ''
      confirmPassword.value = ''
      await router.replace({ path: '/login', query: { reset: 'success' } })
    } else if (mode.value === 'mfa') {
      const destination = await auth.verifyMfa(factorId.value, code.value)
      code.value = ''
      secret.value = ''
      qrCode.value = ''
      await navigateAfterAuth(destination)
    } else {
      const destination = await auth.signIn(email.value, password.value)
      password.value = ''
      await navigateAfterAuth(destination)
    }
  } catch (e) { failure.value = e instanceof Error ? e.message : 'Terjadi kesalahan. Silakan coba kembali.' }
  finally { busy.value = false }
}

async function logout() {
  try { await auth.signOut(); await router.replace('/login') }
  catch (e) { failure.value = e instanceof Error ? e.message : 'Logout gagal.' }
}

watch(mode, () => {
  password.value = ''
  confirmPassword.value = ''
  showPassword.value = false
  failure.value = ''
  message.value = ''
  code.value = ''
  qrCode.value = ''
  secret.value = ''
  factorId.value = ''
  factors.value = []
  consent.value = false
  if (mode.value === 'mfa') void loadFactors()
})
onMounted(async () => {
  await auth.initialize()
  if (route.query.reset === 'success') message.value = 'Kata sandi berhasil diperbarui. Silakan masuk kembali.'
  if (mode.value === 'mfa') await loadFactors()
})
</script>

<template>
  <main class="pd-auth">
    <section class="pd-auth-brand">
      <RouterLink to="/" class="pd-brand-link"><span class="pd-brand-icon"><Building2 :size="24" /></span><span>Pamulang Digital<small>Smart Kelurahan Portal</small></span></RouterLink>
      <div class="pd-auth-intro">
        <span class="pd-auth-kicker">PELAYANAN PUBLIK DIGITAL</span>
        <h2>Satu portal.<br/>Berbagai layanan.</h2>
        <p>Akses administrasi, informasi wilayah, pengaduan masyarakat, dan perkembangan pembangunan dalam satu platform.</p>
        <div class="pd-auth-benefit"><ShieldCheck :size="22"/><span><strong>Keamanan akses</strong><small>Autentikasi dan kewenangan berbasis role.</small></span></div>
        <div class="pd-auth-benefit"><Fingerprint :size="22"/><span><strong>Privasi pengguna</strong><small>Data dan dokumen tidak tersedia untuk publik.</small></span></div>
        <div class="pd-auth-benefit"><CheckCircle2 :size="22"/><span><strong>Proses transparan</strong><small>Pantau setiap tahapan permohonan simulasi.</small></span></div>
      </div>
      <footer>Lingkungan demonstrasi &middot; Bukan layanan resmi pemerintah</footer>
    </section>
    <section class="pd-auth-content">
      <RouterLink to="/" class="pd-auth-back"><ArrowLeft :size="17"/> Kembali ke beranda</RouterLink>
      <div class="pd-auth-form-wrap">
        <span class="pd-auth-kicker">{{ copy.label }}</span>
        <h1>{{ copy.title }}</h1>
        <p class="pd-auth-description">{{ copy.description }}</p>
        <div v-if="backendUnavailable" role="alert" class="pd-auth-alert warning"><AlertCircle :size="19"/><span>Backend belum dikonfigurasi. Portal publik tetap dapat digunakan, tetapi autentikasi belum tersedia.</span></div>
        <div v-if="failure" role="alert" class="pd-auth-alert danger"><AlertCircle :size="19"/><span>{{ failure }}</span></div>
        <div v-if="message" role="status" class="pd-auth-alert success"><CheckCircle2 :size="19"/><span>{{ message }}</span></div>
        <form class="pd-auth-form" @submit.prevent="submit">
          <label v-if="mode === 'register'" class="pd-auth-field"><span>Nama simulasi</span><div class="pd-auth-input"><UserRound :size="18"/><input v-model="fullName" required minlength="2" maxlength="120" autocomplete="name" placeholder="Warga Simulasi"/></div></label>
          <label v-if="['login','register','forgot-password'].includes(mode)" class="pd-auth-field"><span>Alamat email</span><div class="pd-auth-input"><Mail :size="18"/><input v-model="email" type="email" required maxlength="254" autocomplete="email" placeholder="nama@contoh.com"/></div></label>
          <label v-if="isPasswordMode" class="pd-auth-field"><span>Kata sandi</span><div class="pd-auth-input"><LockKeyhole :size="18"/><input v-model="password" :type="showPassword ? 'text' : 'password'" :minlength="mode === 'login' ? undefined : 12" :autocomplete="mode === 'login' ? 'current-password' : 'new-password'" required placeholder="Masukkan kata sandi"/><button type="button" class="pd-password-toggle" :aria-label="showPassword ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'" @click="showPassword = !showPassword"><EyeOff v-if="showPassword" :size="18"/><Eye v-else :size="18"/></button></div><small v-if="mode !== 'login'">Minimal 12 karakter.</small></label>
          <label v-if="['register','reset-password'].includes(mode)" class="pd-auth-field"><span>Konfirmasi kata sandi</span><div class="pd-auth-input"><KeyRound :size="18"/><input v-model="confirmPassword" :type="showPassword ? 'text' : 'password'" autocomplete="new-password" required minlength="12" placeholder="Ulangi kata sandi"/></div></label>
          <div v-if="mode === 'login'" class="pd-auth-options"><RouterLink to="/forgot-password">Lupa kata sandi?</RouterLink></div>
          <label v-if="mode === 'register'" class="pd-auth-consent"><input v-model="consent" type="checkbox" required/><span>Saya memahami bahwa portal ini merupakan lingkungan simulasi dan tidak akan memasukkan NIK, KK, atau dokumen identitas asli.</span></label>
          <template v-if="mode === 'mfa'">
            <div v-if="!factorId" class="pd-mfa-box"><ShieldCheck :size="30"/><strong>Aktifkan autentikasi dua faktor</strong><p>Gunakan aplikasi authenticator untuk menghasilkan kode enam digit.</p><button class="pd-auth-secondary" type="button" :disabled="busy || backendUnavailable" @click="setupMfa">Atur authenticator</button></div>
            <div v-if="secret" class="pd-mfa-box"><img v-if="qrImage" :src="qrImage" alt="Kode QR untuk pendaftaran authenticator" width="180" height="180"/><p>Pindai kode QR atau masukkan kunci pengaturan secara manual.</p><code>{{ secret }}</code><small>Jangan membagikan kunci pengaturan kepada siapa pun.</small></div>
            <label v-if="factors.filter(f => f.status === 'verified').length > 1" class="pd-auth-field"><span>Authenticator</span><select v-model="factorId"><option v-for="factor in factors.filter(f => f.status === 'verified')" :key="factor.id" :value="factor.id">{{ factor.friendly_name || 'Authenticator' }}</option></select></label>
            <label v-if="factorId" class="pd-auth-field"><span>Kode autentikasi</span><div class="pd-auth-input"><ShieldCheck :size="18"/><input v-model="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" minlength="6" maxlength="6" required placeholder="000000"/></div></label>
          </template>
          <button v-if="mode !== 'mfa' || factorId" type="submit" class="pd-auth-submit" :disabled="!canSubmit"><LoaderCircle v-if="busy" class="pd-auth-spinner" :size="19"/><span>{{ busy ? 'Memproses...' : copy.action }}</span><ArrowRight v-if="!busy" :size="18"/></button>
        </form>
        <div class="pd-auth-switch" v-if="mode === 'login'">Belum punya akun? <RouterLink :to="{path:'/register',query:safeRedirect()?{redirect:safeRedirect()}:{}}">Daftar akun</RouterLink></div>
        <div class="pd-auth-switch" v-else-if="mode === 'register'">Sudah punya akun? <RouterLink :to="{path:'/login',query:safeRedirect()?{redirect:safeRedirect()}:{}}">Masuk</RouterLink></div>
        <div class="pd-auth-switch" v-else-if="mode === 'mfa'"><button type="button" class="pd-auth-text-button" @click="logout">Keluar dari akun</button></div>
        <div class="pd-auth-switch" v-else><RouterLink to="/login">Kembali ke halaman masuk</RouterLink></div>
        <div class="pd-auth-privacy"><ShieldCheck :size="14"/><span>Akun simulasi. Gunakan informasi pengujian, bukan data identitas warga.</span></div>
      </div>
      <footer class="pd-auth-footer">Pamulang Digital &middot; <RouterLink to="/privasi">Privasi</RouterLink></footer>
    </section>
  </main>
</template>

<style scoped>
.pd-auth{min-height:100dvh;display:grid;grid-template-columns:minmax(330px,42%) minmax(0,1fr);background:var(--surface,#fff);color:var(--text,#1d1d1f);font-family:inherit}.pd-auth-brand{display:flex;flex-direction:column;justify-content:space-between;min-height:100dvh;padding:clamp(32px,5vw,78px);background:radial-gradient(ellipse at 100% 15%,#0f966f 0,transparent 48%),linear-gradient(145deg,#064e3b,#022c22);color:#fff}.pd-brand-link{display:flex;align-items:center;gap:14px;font-size:20px;font-weight:700;color:white;text-decoration:none}.pd-brand-icon{display:grid;place-items:center;width:48px;height:48px;border-radius:14px;background:#ffffff20;border:1px solid #ffffff30}.pd-brand-link small{display:block;font-size:12px;font-weight:400;color:#d1fae5;margin-top:3px}.pd-auth-intro{max-width:510px;margin:64px 0}.pd-auth-kicker{font-size:11px;font-weight:700;letter-spacing:.13em;color:#047857}.pd-auth-brand .pd-auth-kicker{color:#a7f3d0}.pd-auth-intro h2{font-size:clamp(38px,4.8vw,68px);line-height:1.05;letter-spacing:-.055em;margin:18px 0 22px;color:white;font-weight:700}.pd-auth-intro>p{font-size:16px;line-height:1.75;color:#d1fae5;margin-bottom:42px}.pd-auth-benefit{display:flex;align-items:flex-start;gap:14px;margin-top:24px;color:#a7f3d0}.pd-auth-benefit svg{flex-shrink:0}.pd-auth-benefit strong,.pd-auth-benefit small{display:block}.pd-auth-benefit strong{font-size:14px;color:white}.pd-auth-benefit small{font-size:12px;line-height:1.6;margin-top:4px;color:#d1fae5}.pd-auth-brand footer{font-size:12px;color:#a7f3d0;line-height:1.5}.pd-auth-content{position:relative;display:flex;flex-direction:column;align-items:center;justify-content:center;min-width:0;padding:90px 32px 72px}.pd-auth-back{position:absolute;top:32px;left:clamp(24px,4vw,56px);display:flex;align-items:center;gap:8px;font-size:13px;color:var(--muted,#68686d);text-decoration:none}.pd-auth-form-wrap{width:100%;max-width:420px}.pd-auth-form-wrap h1{font-size:clamp(30px,3vw,42px);line-height:1.1;letter-spacing:-.045em;margin:14px 0 12px;font-weight:700}.pd-auth-description{font-size:15px;line-height:1.65;color:var(--muted,#68686d);margin:0 0 28px}.pd-auth-form{display:grid;gap:18px}.pd-auth-field{display:grid;gap:8px;font-size:13px;font-weight:600;min-width:0}.pd-auth-field small{color:var(--muted,#68686d);font-size:11px;font-weight:400}.pd-auth-input{display:flex;align-items:center;gap:12px;border:1px solid var(--border,#e5e5ea);background:var(--bg,#f5f5f7);border-radius:13px;min-height:52px;padding:0 14px;color:var(--muted,#68686d)}.pd-auth-input:focus-within{outline:2px solid #059669;outline-offset:2px}.pd-auth-input>svg{flex-shrink:0}.pd-auth-input input{border:0;background:transparent;outline:none!important;width:100%;min-width:0;padding:13px 0;color:var(--text,#1d1d1f);font:inherit;font-size:14px;font-weight:400}.pd-auth-field select{width:100%;padding:13px;border:1px solid var(--border,#e5e5ea);border-radius:12px;background:var(--surface,#fff);color:inherit}.pd-password-toggle,.pd-auth-text-button{background:none;border:0;color:var(--muted,#68686d);padding:8px;cursor:pointer;display:inline-flex;align-items:center}.pd-auth-options{display:flex;justify-content:flex-end;font-size:13px}.pd-auth-options a,.pd-auth-switch a,.pd-auth-text-button,.pd-auth-footer a{color:#047857;text-decoration:none;font-weight:600}.pd-auth-consent{display:flex;gap:10px;align-items:flex-start;font-size:12px;line-height:1.6;color:var(--muted,#68686d)}.pd-auth-consent input{margin-top:3px;accent-color:#047857;flex-shrink:0;width:17px;height:17px}.pd-auth-submit,.pd-auth-secondary{display:flex;align-items:center;justify-content:center;gap:10px;border:0;border-radius:13px;min-height:52px;padding:14px 20px;background:#047857;color:white;font:inherit;font-weight:600;font-size:14px;cursor:pointer;transition:background .15s}.pd-auth-submit:hover,.pd-auth-secondary:hover{background:#065f46}.pd-auth-submit:disabled,.pd-auth-secondary:disabled{opacity:.5;cursor:not-allowed}.pd-auth-switch{text-align:center;font-size:13px;color:var(--muted,#68686d);margin-top:24px}.pd-auth-privacy{display:flex;gap:7px;align-items:flex-start;justify-content:center;font-size:11px;line-height:1.6;color:var(--muted,#68686d);text-align:center;margin-top:28px;padding-top:20px;border-top:1px solid var(--border,#e5e5ea)}.pd-auth-privacy svg{flex-shrink:0;margin-top:2px}.pd-auth-footer{position:absolute;bottom:26px;font-size:11px;color:var(--muted,#68686d)}.pd-auth-alert{display:flex;align-items:flex-start;gap:10px;padding:12px 14px;border-radius:12px;font-size:13px;line-height:1.5;margin-bottom:16px}.pd-auth-alert svg{flex-shrink:0}.pd-auth-alert.warning{background:#fef3c7;color:#92400e}.pd-auth-alert.danger{background:#fee2e2;color:#991b1b}.pd-auth-alert.success{background:#d1fae5;color:#065f46}.pd-mfa-box{display:grid;justify-items:center;gap:12px;border:1px solid var(--border,#e5e5ea);border-radius:16px;padding:24px;text-align:center;color:var(--text,#1d1d1f)}.pd-mfa-box p,.pd-mfa-box small{font-size:12px;color:var(--muted,#68686d);line-height:1.6;margin:0}.pd-mfa-box code{max-width:100%;overflow-wrap:anywhere;font-size:12px;user-select:all}.pd-mfa-box img{background:white;border-radius:8px}.pd-auth-spinner{animation:pd-auth-spin 1s linear infinite}@keyframes pd-auth-spin{to{transform:rotate(360deg)}}.pd-auth a:focus-visible,.pd-auth button:focus-visible,.pd-auth input[type=checkbox]:focus-visible{outline:2px solid #10b981;outline-offset:3px}@media(max-width:800px){.pd-auth{grid-template-columns:1fr}.pd-auth-brand{min-height:auto;padding:22px 24px}.pd-brand-link{font-size:17px}.pd-brand-icon{width:40px;height:40px}.pd-auth-intro,.pd-auth-brand footer{display:none}.pd-auth-content{min-height:calc(100dvh - 84px);padding:80px 24px 70px;justify-content:flex-start}.pd-auth-back{top:25px;left:24px}.pd-auth-form-wrap{max-width:440px}}@media(max-width:360px){.pd-auth-content{padding-left:18px;padding-right:18px}.pd-auth-brand{padding-left:18px;padding-right:18px}}@media(prefers-reduced-motion:reduce){.pd-auth-spinner{animation:none}.pd-auth-submit,.pd-auth-secondary{transition:none}}
</style>
