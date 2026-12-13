import { computed, ref, shallowRef } from 'vue'
import { defineStore } from 'pinia'
import type { Session } from '@supabase/supabase-js'
import { supabase, requireBackend, backendConfigured, backendConfigError } from './supabase'

export type Role = 'citizen' | 'rt_head' | 'rw_head' | 'service_officer' | 'village_operator' | 'village_admin' | 'village_secretary' | 'village_head' | 'super_admin'
export type Assignment = { role: Role; village_id: string | null; neighborhood_id: string | null; permissions: string[] }
export type AccessContext = { active: boolean; aal: 'aal1' | 'aal2'; assignments: Assignment[] }
export type UserProfile = { id: string; full_name: string; avatar_path: string | null; active: boolean; verified_at: string | null }

const roleNames: Record<Role, string> = {
  citizen: 'Warga', rt_head: 'Ketua RT', rw_head: 'Ketua RW',
  service_officer: 'Petugas Pelayanan', village_operator: 'Operator Kelurahan',
  village_admin: 'Admin Kelurahan', village_secretary: 'Sekretaris Kelurahan',
  village_head: 'Lurah', super_admin: 'Super Admin'
}

const validRoles = new Set(Object.keys(roleNames))

function parseAccess(value: unknown): AccessContext {
  if (!value || typeof value !== 'object') throw new Error('Respons otorisasi tidak valid.')
  const context = value as Record<string, unknown>
  if (typeof context.active !== 'boolean' || !Array.isArray(context.assignments) || !['aal1', 'aal2'].includes(String(context.aal))) throw new Error('Respons otorisasi tidak valid.')
  const assignments = context.assignments.map((entry: unknown): Assignment => {
    if (!entry || typeof entry !== 'object') throw new Error('Penugasan akses tidak valid.')
    const a = entry as Record<string, unknown>
    if (!validRoles.has(String(a.role)) || !Array.isArray(a.permissions) || a.permissions.some(p => typeof p !== 'string')) throw new Error('Penugasan akses tidak valid.')
    if (a.village_id !== null && typeof a.village_id !== 'string') throw new Error('Wilayah akses tidak valid.')
    if (a.neighborhood_id !== null && typeof a.neighborhood_id !== 'string') throw new Error('Lingkungan akses tidak valid.')
    return { role: a.role as Role, village_id: a.village_id as string | null, neighborhood_id: a.neighborhood_id as string | null, permissions: a.permissions as string[] }
  })
  return { active: context.active, aal: context.aal as 'aal1' | 'aal2', assignments }
}

export const useAuthStore = defineStore('auth', () => {
  const session = shallowRef<Session | null>(null)
  const profile = ref<UserProfile | null>(null)
  const access = ref<AccessContext | null>(null)
  const initialized = ref(false)
  const loading = ref(false)
  const accessLoading = ref(false)
  const error = ref('')
  const recoveryMode = ref(false)
  let initializing: Promise<void> | null = null
  let accessRequest = 0
  let pendingAccess: { token: string; promise: Promise<void> } | null = null
  let authRevision = 0
  let unsubscribe: (() => void) | null = null

  const user = computed(() => session.value?.user || null)
  const authenticated = computed(() => Boolean(session.value?.user))
  const authorized = computed(() => Boolean(authenticated.value && access.value?.active && profile.value?.active && profile.value.id === user.value?.id))
  const assignments = computed(() => authorized.value ? access.value?.assignments || [] : [])
  const effectiveAssignments = computed(() => assignments.value.filter(a => a.role === 'citizen' || access.value?.aal === 'aal2'))
  const permissions = computed(() => new Set(effectiveAssignments.value.flatMap(a => a.permissions)))
  const needsMfa = computed(() => authorized.value && assignments.value.some(a => a.role !== 'citizen') && access.value?.aal !== 'aal2')
  const roleLabels = computed(() => [...new Set(assignments.value.map(a => roleNames[a.role]))])
  const displayName = computed(() => profile.value?.full_name || user.value?.email?.split('@')[0] || 'Pengguna')
  const villageIds = computed(() => [...new Set(effectiveAssignments.value.map(a => a.village_id).filter((id): id is string => Boolean(id)))])
  const defaultRoute = computed(() => {
    if (!authorized.value) return '/login'
    if (needsMfa.value) return '/mfa'
    if (permissions.value.has('admin.access')) return '/admin'
    if (permissions.value.has('executive.access')) return '/executive'
    if (permissions.value.has('community.access')) return '/community'
    if (permissions.value.has('citizen.access')) return '/app'
    return '/forbidden'
  })

  function hasPermission(permission: string): boolean {
    return authorized.value && permissions.value.has(permission)
  }

  function clearAccess() {
    pendingAccess = null
    accessRequest++
    profile.value = null
    access.value = null
    accessLoading.value = false
  }

  async function refreshAccess(): Promise<void> {
    const token = session.value?.access_token
    if (!token) { clearAccess(); return }
    if (pendingAccess?.token === token) return pendingAccess.promise
    const promise = loadAccess()
    pendingAccess = { token, promise }
    try {
      await promise
    } finally {
      if (pendingAccess?.promise === promise) pendingAccess = null
    }
  }

  async function loadAccess(): Promise<void> {
    const currentSession = session.value
    const request = ++accessRequest
    profile.value = null
    access.value = null
    if (!currentSession || !supabase) { accessLoading.value = false; return }
    accessLoading.value = true
    try {
      const [context, account] = await Promise.all([
        supabase.rpc('get_my_access'),
        supabase.from('profiles').select('id,full_name,avatar_path,active,verified_at').eq('id', currentSession.user.id).single()
      ])
      if (request !== accessRequest || session.value?.user.id !== currentSession.user.id) return
      if (context.error || account.error || !account.data) throw new Error('Data profil atau hak akses belum tersedia.')
      const parsed = parseAccess(context.data)
      if (account.data.id !== currentSession.user.id) throw new Error('Identitas akun tidak sesuai.')
      profile.value = account.data as UserProfile
      access.value = parsed
      error.value = parsed.active && account.data.active ? '' : 'Akun tidak aktif. Hubungi pengelola portal.'
    } catch (cause) {
      if (request === accessRequest) {
        access.value = null
        profile.value = null
        error.value = cause instanceof Error ? cause.message : 'Hak akses gagal dimuat.'
      }
    } finally {
      if (request === accessRequest) accessLoading.value = false
    }
  }

  function setSession(next: Session | null) {
    if (session.value?.user.id !== next?.user.id || session.value?.access_token !== next?.access_token) clearAccess()
    session.value = next
    if (!next) clearAccess()
  }

  async function initialize(): Promise<void> {
    if (initialized.value) return
    if (initializing) return initializing
    initializing = (async () => {
      if (!supabase) { error.value = backendConfigError || ''; initialized.value = true; return }
      try {
        if (!unsubscribe) {
          const listener = supabase.auth.onAuthStateChange((event, next) => {
            const revision = ++authRevision
            if (event === 'PASSWORD_RECOVERY') recoveryMode.value = true
            if (event === 'SIGNED_OUT') recoveryMode.value = false
            setSession(next)
            // Avoid awaiting Supabase operations inside its synchronous auth callback.
            setTimeout(() => {
              if (revision !== authRevision || !initialized.value) return
              if (session.value && !authorized.value) void refreshAccess()
            }, 0)
          })
          unsubscribe = () => listener.data.subscription.unsubscribe()
        }
        const revision = authRevision
        const result = await supabase.auth.getSession()
        if (result.error) throw result.error
        if (revision === authRevision) setSession(result.data.session)
        if (session.value) await refreshAccess()
      } catch {
        clearAccess()
        error.value = 'Sesi pengguna tidak dapat diverifikasi.'
      } finally {
        initialized.value = true
      }
    })()
    try { await initializing } finally { initializing = null }
  }

  async function signIn(email: string, password: string) {
    loading.value = true
    error.value = ''
    try {
      const client = requireBackend()
      const result = await client.auth.signInWithPassword({ email: email.trim(), password })
      if (result.error || !result.data.session) throw new Error('Login gagal. Periksa email dan kata sandi atau status verifikasi akun.')
      recoveryMode.value = false
      setSession(result.data.session)
      await refreshAccess()
      if (!authorized.value) throw new Error(error.value || 'Hak akses akun belum tersedia.')
      return defaultRoute.value
    } catch (cause) {
      error.value = cause instanceof Error ? cause.message : 'Login gagal.'
      throw new Error(error.value)
    } finally { loading.value = false }
  }

  async function register(fullName: string, email: string, password: string) {
    loading.value = true
    error.value = ''
    try {
      if (fullName.trim().length < 2 || fullName.trim().length > 120 || password.length < 12) throw new Error('Gunakan nama simulasi yang valid dan kata sandi minimal 12 karakter.')
      const result = await requireBackend().auth.signUp({ email: email.trim(), password, options: { data: { full_name: fullName.trim() }, emailRedirectTo: `${window.location.origin}/login` } })
      if (result.error) throw new Error('Pendaftaran belum berhasil. Periksa formulir dan coba kembali.')
      if (result.data.session) {
        setSession(result.data.session)
        await refreshAccess()
      }
      return { requiresConfirmation: !result.data.session }
    } catch (cause) {
      error.value = cause instanceof Error ? cause.message : 'Pendaftaran gagal.'
      throw new Error(error.value)
    } finally { loading.value = false }
  }

  async function requestPasswordReset(email: string) {
    const result = await requireBackend().auth.resetPasswordForEmail(email.trim(), { redirectTo: `${window.location.origin}/reset-password` })
    if (result.error) throw new Error('Permintaan pemulihan belum dapat diproses. Coba kembali nanti.')
  }

  async function resetPassword(password: string) {
    if (!session.value || !recoveryMode.value) throw new Error('Sesi pemulihan tidak tersedia. Buka kembali tautan pemulihan.')
    if (password.length < 12) throw new Error('Kata sandi minimal 12 karakter.')
    const result = await requireBackend().auth.updateUser({ password })
    if (result.error) throw new Error('Kata sandi belum berhasil diperbarui.')
    recoveryMode.value = false
    await signOut()
  }

  async function listMfaFactors() {
    const result = await requireBackend().auth.mfa.listFactors()
    if (result.error) throw new Error('Faktor autentikasi belum dapat dimuat.')
    return result.data.totp
  }

  async function enrollMfa() {
    if (!authenticated.value || !authorized.value) throw new Error('Login terlebih dahulu.')
    const result = await requireBackend().auth.mfa.enroll({ factorType: 'totp', friendlyName: 'Pamulang Digital' })
    if (result.error || result.data.type !== 'totp') throw new Error('Pendaftaran MFA gagal.')
    return { factorId: result.data.id, qrCode: result.data.totp.qr_code, secret: result.data.totp.secret }
  }

  async function verifyMfa(factorId: string, code: string) {
    if (!authenticated.value || !authorized.value) throw new Error('Sesi pengguna tidak valid.')
    if (!/^\d{6}$/.test(code)) throw new Error('Masukkan enam digit kode autentikasi.')
    const client = requireBackend()
    const result = await client.auth.mfa.challengeAndVerify({ factorId, code })
    if (result.error) throw new Error('Kode autentikasi tidak valid atau kedaluwarsa.')
    const current = await client.auth.getSession()
    if (current.error || !current.data.session) throw new Error('Sesi MFA tidak tersedia.')
    setSession(current.data.session)
    await refreshAccess()
    if (access.value?.aal !== 'aal2') throw new Error('Verifikasi MFA belum dikonfirmasi oleh backend.')
    return defaultRoute.value
  }

  async function signOut() {
    if (supabase) {
      const result = await supabase.auth.signOut({ scope: 'local' })
      if (result.error) throw new Error('Logout belum berhasil. Silakan coba kembali.')
    }
    authRevision++
    session.value = null
    recoveryMode.value = false
    clearAccess()
    error.value = ''
  }

  function disposeAuth() {
    unsubscribe?.()
    unsubscribe = null
    authRevision++
    clearAccess()
    session.value = null
    initialized.value = false
  }

  return { session, user, profile, access, initialized, loading, accessLoading, error, recoveryMode, authenticated, authorized, assignments, effectiveAssignments, permissions, needsMfa, roleLabels, displayName, villageIds, defaultRoute, backendConfigured, backendConfigError, hasPermission, initialize, refreshAccess, signIn, register, requestPasswordReset, resetPassword, listMfaFactors, enrollMfa, verifyMfa, signOut, disposeAuth }
})
