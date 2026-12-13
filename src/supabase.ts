import { createClient, type SupabaseClient } from '@supabase/supabase-js'

const url = String(import.meta.env.VITE_SUPABASE_URL || '').trim()
const key = String(import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY || import.meta.env.VITE_SUPABASE_ANON_KEY || '').trim()

function isPublicKey(value: string): boolean {
  if (value.startsWith('sb_publishable_')) return true
  if (value.startsWith('sb_secret_')) return false
  try {
    const payload = value.split('.')[1]
    if (!payload) return false
    const decoded = JSON.parse(atob(payload.replace(/-/g, '+').replace(/_/g, '/')))
    return decoded.role === 'anon'
  } catch {
    return false
  }
}

function initialize(): { client: SupabaseClient | null; error: string | null } {
  if (!url || !key) return { client: null, error: 'Koneksi backend belum dikonfigurasi.' }
  if (!isPublicKey(key)) return { client: null, error: 'Gunakan Supabase publishable key atau anon key. Kredensial administratif tidak boleh digunakan di frontend.' }
  try {
    const endpoint = new URL(url)
    const local = ['localhost', '127.0.0.1', '[::1]'].includes(endpoint.hostname)
    if (endpoint.protocol !== 'https:' && !(local && endpoint.protocol === 'http:')) {
      return { client: null, error: 'Endpoint backend wajib menggunakan HTTPS.' }
    }
    return {
      client: createClient(url, key, {
        auth: {
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUrl: true,
          flowType: 'pkce',
          storageKey: 'pamulang-auth-session'
        }
      }),
      error: null
    }
  } catch {
    return { client: null, error: 'Konfigurasi backend tidak valid.' }
  }
}

const connection = initialize()
export const supabase = connection.client
export const backendConfigured = supabase !== null
export const backendConfigError = connection.error

export function requireBackend(): SupabaseClient {
  if (!supabase) throw new Error(backendConfigError || 'Backend tidak tersedia.')
  return supabase
}
