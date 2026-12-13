<script setup lang="ts">
import { ShieldCheck, FileCheck2, Info, ArrowLeft } from 'lucide-vue-next'
</script>
<template>
<main class="dv-root">
 <nav><RouterLink to="/" class="dv-brand">Pamulang Digital</RouterLink><RouterLink to="/"><ArrowLeft :size="16"/> Beranda</RouterLink></nav>
 <div class="dv-content">
  <span class="dv-tag">DOCUMENT VERIFICATION</span>
  <h1>Verifikasi dokumen.</h1>
  <p>Halaman pemeriksaan keaslian dokumen pelayanan digital.</p>
  <section class="dv-card"><FileCheck2 :size="36"/><h2>Verifikasi belum tersedia</h2><p>Portal demonstrasi belum memiliki layanan penerbitan dokumen resmi dan tanda tangan elektronik yang terotorisasi. Keaslian dokumen tidak dapat dikonfirmasi melalui halaman ini.</p><div class="dv-notice"><Info :size="20"/><span>Status ini tidak berarti dokumen tersebut palsu atau tidak sah.</span></div><RouterLink to="/app/dokumen" class="dv-button">Lihat dokumen saya</RouterLink></section>
  <div class="dv-privacy"><ShieldCheck :size="18"/><span>Jangan memasukkan NIK, nomor KK, atau dokumen identitas asli.</span></div>
 </div>
</main>
</template>
<style scoped>
.dv-root{min-height:100dvh;background:var(--bg,#f5f5f7);color:var(--text,#1d1d1f)}.dv-root nav{display:flex;align-items:center;justify-content:space-between;gap:16px;padding:20px max(20px,calc((100% - 1040px)/2));background:var(--surface,#fff);border-bottom:1px solid var(--border,#e5e5ea)}.dv-root nav a{display:inline-flex;align-items:center;gap:8px;text-decoration:none;color:inherit;font-size:13px}.dv-root nav .dv-brand{font-size:20px;font-weight:750;letter-spacing:-.04em}.dv-content{max-width:720px;margin:auto;padding:60px 20px;display:grid;gap:18px}.dv-tag{color:#047857;font-size:11px;font-weight:700;letter-spacing:.12em}.dv-content h1{font-size:clamp(30px,5vw,48px);letter-spacing:-.045em;margin:0}.dv-content p{font-size:15px;line-height:1.8;color:var(--muted,#68686d);margin:0}.dv-card{display:grid;gap:16px;background:var(--surface,#fff);border:1px solid var(--border,#e5e5ea);border-radius:20px;padding:28px}.dv-card h2{font-size:23px;margin:0;letter-spacing:-.03em}.dv-card svg,.dv-privacy svg{color:#047857;flex-shrink:0}.dv-notice,.dv-privacy{display:flex;align-items:flex-start;gap:10px;font-size:13px;line-height:1.6}.dv-notice{padding:15px;background:var(--soft,#ecfdf5);border-radius:12px}.dv-button{display:inline-flex;justify-content:center;align-items:center;min-height:44px;padding:12px 18px;background:#047857;color:white;text-decoration:none;border-radius:10px;font-size:13px;font-weight:600;justify-self:start}.dv-root a:focus-visible{outline:2px solid #059669;outline-offset:3px}@media(max-width:600px){.dv-content{padding:32px 16px}.dv-card{padding:20px}.dv-button{width:100%}}
</style>
