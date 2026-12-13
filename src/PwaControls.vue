<script setup lang="ts">
import { ref } from 'vue'
import { Download, WifiOff, RefreshCw, X, Smartphone } from 'lucide-vue-next'
import { pwaOnline, pwaInstallable, pwaInstalled, pwaUpdateAvailable, pwaError, installPwa, applyPwaUpdate } from './pwa'
const dismissed=ref(false), updating=ref(false), installing=ref(false)
async function install(){installing.value=true;try{await installPwa()}finally{installing.value=false}}
function update(){updating.value=applyPwaUpdate()}
</script>
<template>
 <aside v-if="!pwaOnline||pwaUpdateAvailable||(pwaInstallable&&!pwaInstalled&&!dismissed)||pwaError" class="pwa-controls" aria-label="Status aplikasi">
  <section v-if="!pwaOnline" class="pwa-item" role="status"><WifiOff :size="21"/><div><strong>Anda sedang offline</strong><p>Layanan digital memerlukan koneksi internet.</p></div></section>
  <section v-if="pwaUpdateAvailable" class="pwa-item"><RefreshCw :size="21"/><div><strong>Pembaruan tersedia</strong><p>Simpan pekerjaan sebelum memperbarui aplikasi.</p><button type="button" :disabled="updating" @click="update">{{updating?'Memperbarui...':'Perbarui aplikasi'}}</button></div></section>
  <section v-if="pwaInstallable&&!pwaInstalled&&!dismissed" class="pwa-item"><Smartphone :size="23"/><div><strong>Instal Pamulang Digital</strong><p>Akses portal langsung dari layar utama perangkat.</p><button type="button" :disabled="installing" @click="install"><Download :size="15"/> Instal aplikasi</button></div><button type="button" class="pwa-close" aria-label="Tutup penawaran instalasi" @click="dismissed=true"><X :size="18"/></button></section>
  <section v-if="pwaError" class="pwa-item" role="status"><p>{{pwaError}}</p></section>
 </aside>
</template>
<style scoped>
.pwa-controls{position:fixed;z-index:1200;bottom:max(20px,env(safe-area-inset-bottom));left:20px;display:grid;gap:10px;width:min(350px,calc(100vw - 40px));pointer-events:none}.pwa-item{display:flex;align-items:flex-start;gap:12px;padding:16px;border:1px solid var(--border,#e5e5ea);border-radius:16px;background:var(--surface,#fff);color:var(--text,#1d1d1f);box-shadow:0 8px 30px #00000012;pointer-events:auto}.pwa-item>svg{flex-shrink:0;color:var(--primary,#047857);margin-top:2px}.pwa-item>div{flex:1;min-width:0}.pwa-item strong{font-size:14px}.pwa-item p{font-size:12px;line-height:1.6;color:var(--muted,#68686d);margin:5px 0}.pwa-item button{display:inline-flex;align-items:center;justify-content:center;gap:7px;min-height:44px;border:0;background:#047857;color:white;border-radius:9px;padding:9px 13px;font:inherit;font-size:12px;font-weight:600;cursor:pointer;margin-top:8px}.pwa-item button.pwa-close{padding:0;min-width:44px;background:transparent;color:inherit;margin-top:-6px}.pwa-item button:disabled{opacity:.5;cursor:not-allowed}.pwa-item button:focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:600px){.pwa-controls{left:12px;bottom:max(12px,env(safe-area-inset-bottom));width:calc(100vw - 24px)}}
</style>
