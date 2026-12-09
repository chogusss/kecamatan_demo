<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref, watch } from 'vue'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'
import { geography } from './pamulangContent'
import { facilityCoordinates } from './facilityCoordinates'

type Facility = { id: string; name: string; address: string; category: string; mapUrl: string }
const props = defineProps<{ facilities: Facility[] }>()
const container = ref<HTMLElement | null>(null)
const status = ref<'loading' | 'ready' | 'error'>('loading')
const markerCount = ref(0)
let map: L.Map | undefined
let tiles: L.TileLayer | undefined
let markers: L.LayerGroup | undefined
let timer: ReturnType<typeof setTimeout> | undefined
let observer: ResizeObserver | undefined
let loadedTiles = 0
const reducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches
function clearTimer() { if (timer !== undefined) clearTimeout(timer) }
function startTimeout() { clearTimer(); timer = setTimeout(() => { if (status.value === 'loading') status.value = 'error' }, 12000) }
function updateMarkers() {
  if (!map || !markers) return
  markers.clearLayers()
  const positions: L.LatLngTuple[] = []
  for (const facility of props.facilities) {
    const coordinate = facilityCoordinates[facility.id]
    if (!coordinate) continue
    const position: L.LatLngTuple = [coordinate.lat, coordinate.lng]
    positions.push(position)
    const popup = document.createElement('div')
    const name = document.createElement('strong')
    name.textContent = facility.name
    const address = document.createElement('p')
    address.textContent = facility.address
    const category = document.createElement('p')
    category.textContent = facility.category
    const link = document.createElement('a')
    link.href = facility.mapUrl
    link.target = '_blank'
    link.rel = 'noopener noreferrer'
    link.textContent = 'Petunjuk lokasi'
    popup.append(name, address, category, link)
    L.marker(position, {
      title: facility.name,
      alt: facility.name,
      icon: L.divIcon({ className: 'facility-map-marker', html: '<span></span>', iconSize: [28, 34], iconAnchor: [14, 32], popupAnchor: [0, -30] })
    }).bindPopup(popup).addTo(markers)
  }
  markerCount.value = positions.length
  if (positions.length > 1) map.fitBounds(L.latLngBounds(positions), { padding: [40, 40], maxZoom: 15, animate: !reducedMotion() })
  else if (positions.length === 1) map.setView(positions[0], 15, { animate: !reducedMotion() })
  else map.setView([geography.center.lat, geography.center.lng], geography.center.zoom, { animate: false })
}
function initialize() {
  if (!container.value) return
  clearTimer()
  observer?.disconnect()
  map?.remove()
  map = undefined
  status.value = 'loading'
  loadedTiles = 0
  startTimeout()
  try {
    map = L.map(container.value, { scrollWheelZoom: false, zoomAnimation: !reducedMotion(), fadeAnimation: !reducedMotion(), markerZoomAnimation: !reducedMotion() }).setView([geography.center.lat, geography.center.lng], geography.center.zoom)
    tiles = L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors' })
    tiles.on('tileload', () => { loadedTiles++; status.value = 'ready'; clearTimer() })
    tiles.on('load', () => { if (!loadedTiles) status.value = 'error'; clearTimer() })
    tiles.addTo(map)
    markers = L.layerGroup().addTo(map)
    updateMarkers()
    observer = new ResizeObserver(() => map?.invalidateSize({ pan: false }))
    observer.observe(container.value)
  } catch { status.value = 'error'; clearTimer() }
}
onMounted(initialize)
watch(() => props.facilities, updateMarkers)
onBeforeUnmount(() => { clearTimer(); observer?.disconnect(); map?.remove() })
</script>

<template>
  <div class="facility-map-shell">
    <div ref="container" class="facility-leaflet-map" aria-label="Peta interaktif fasilitas Kecamatan Pamulang"></div>
    <div v-if="status === 'loading'" class="facility-map-status" role="status">Memuat peta wilayah Pamulang...</div>
    <div v-else-if="status === 'error'" class="facility-map-status" role="alert">
      <strong>Peta dasar belum dapat dimuat.</strong>
      <p>Periksa koneksi internet atau gunakan petunjuk lokasi pada direktori fasilitas.</p>
      <button class="button outline" @click="initialize">Coba lagi</button>
    </div>
    <div class="facility-map-summary" aria-live="polite">{{ markerCount }} dari {{ facilities.length }} fasilitas memiliki koordinat referensi.</div>
  </div>
</template>

<style scoped>
.facility-map-shell{position:relative;min-height:420px;width:100%;isolation:isolate;background:var(--surface);display:flex;flex-direction:column}
.facility-leaflet-map{width:100%;min-height:390px;flex:1;z-index:0;background:#e5e7eb}
.facility-map-status{position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);width:min(340px,calc(100% - 72px));padding:20px;background:var(--surface);color:var(--text);border:1px solid var(--border);border-radius:8px;z-index:500;text-align:center;font-size:14px}
.facility-map-status p{margin:8px 0 14px;font-size:14px}
.facility-map-summary{padding:10px 15px;color:var(--muted);font-size:13px;border-top:1px solid var(--border)}
:deep(.facility-map-marker span){display:block;width:26px;height:26px;background:#047857;border:3px solid white;border-radius:50% 50% 50% 0;transform:rotate(-45deg);box-shadow:0 1px 3px #0003}
:deep(.leaflet-popup-content p){margin:6px 0;color:#334155}
@media(max-width:640px){.facility-map-shell{min-height:330px}.facility-leaflet-map{min-height:300px}}
</style>
