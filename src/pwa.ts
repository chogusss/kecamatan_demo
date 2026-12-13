import { ref } from 'vue'

interface InstallPromptEvent extends Event {
  prompt(): Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed'; platform: string }>
}

export const pwaOnline = ref(navigator.onLine)
export const pwaInstallable = ref(false)
export const pwaInstalled = ref(window.matchMedia('(display-mode: standalone)').matches)
export const pwaUpdateAvailable = ref(false)
export const pwaReady = ref(false)
export const pwaError = ref('')
let deferredPrompt: InstallPromptEvent | null = null
let registration: ServiceWorkerRegistration | null = null
let initialized = false
let updating = false

export async function initializePwa() {
  if (initialized) return
  initialized = true
  window.addEventListener('online', () => { pwaOnline.value = true })
  window.addEventListener('offline', () => { pwaOnline.value = false })
  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault()
    deferredPrompt = event as InstallPromptEvent
    pwaInstallable.value = true
  })
  window.addEventListener('appinstalled', () => {
    pwaInstalled.value = true
    pwaInstallable.value = false
    deferredPrompt = null
  })
  if (!import.meta.env.PROD || !window.isSecureContext || !('serviceWorker' in navigator)) return
  try {
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      if (updating) window.location.reload()
    })
    registration = await navigator.serviceWorker.register('/sw.js', { scope: '/', updateViaCache: 'none' })
    pwaReady.value = Boolean(registration.active)
    pwaUpdateAvailable.value = Boolean(registration.waiting && navigator.serviceWorker.controller)
    registration.addEventListener('updatefound', () => {
      const worker = registration?.installing
      if (!worker) return
      worker.addEventListener('statechange', () => {
        if (worker.state === 'installed') {
          if (navigator.serviceWorker.controller) pwaUpdateAvailable.value = true
          else pwaReady.value = true
        }
      })
    })
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible' && navigator.onLine) void registration?.update().catch(() => {})
    })
  } catch {
    pwaError.value = 'Fitur instalasi offline belum tersedia.'
  }
}

export async function installPwa(): Promise<boolean> {
  const prompt = deferredPrompt
  if (!prompt) return false
  deferredPrompt = null
  pwaInstallable.value = false
  try {
    await prompt.prompt()
    const result = await prompt.userChoice
    return result.outcome === 'accepted'
  } catch {
    pwaError.value = 'Instalasi tidak dapat diproses. Gunakan menu instalasi browser.'
    return false
  }
}

export function applyPwaUpdate(): boolean {
  if (!registration?.waiting) return false
  updating = true
  registration.waiting.postMessage({ type: 'SKIP_WAITING' })
  return true
}
