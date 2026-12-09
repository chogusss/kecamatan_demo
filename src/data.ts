import { identity, districtStatistics } from './pamulangData'
import { publicServices, publicFaq } from './pamulangServices'
import { publicNews, transparency } from './pamulangContent'

export const site = {
  name: identity.appName,
  tagline: identity.tagline,
  area: 'Kecamatan Pamulang, Kota Tangerang Selatan',
  demo: true,
  period: districtStatistics.period,
  source: 'Data referensi publik dari pengguna; menunggu validasi resmi'
}

export const navigation = [
  { label: 'Beranda', href: '#beranda' },
  { label: 'Profil', href: '#profil' },
  { label: 'Layanan', href: '#layanan' },
  { label: 'Statistik', href: '#statistik' },
  { label: 'Peta', href: '#peta' },
  { label: 'Berita', href: '#berita' },
  { label: 'Galeri', href: '#galeri' }
]

export const services = publicServices

export const statistics = [
  { label: 'Total Penduduk', value: districtStatistics.population, icon: 'Users', suffix: 'jiwa' },
  { label: 'Luas Wilayah', value: districtStatistics.area, icon: 'Map', suffix: 'km²' },
  { label: 'Kepadatan Penduduk', value: districtStatistics.density, icon: 'House', suffix: 'jiwa/km²' },
  { label: 'Jumlah Kelurahan', value: districtStatistics.villages, icon: 'Landmark', suffix: 'kelurahan' }
]

export const serviceStatus = [
  { label: 'Selesai', value: 74, color: '#047857' },
  { label: 'Dalam Proses', value: 18, color: '#F59E0B' },
  { label: 'Menunggu', value: 8, color: '#94A3B8' }
]

export const budget = transparency
export const news = publicNews.map(n => ({ ...n, body: n.description }))

export const events: Array<{ date: string; title: string; category: string; location: string }> = []

export const mapLayers = [
  { id: 'administrasi', label: 'Batas administrasi', icon: 'Map' },
  { id: 'pemerintahan', label: 'Pemerintahan', icon: 'Landmark' },
  { id: 'pendidikan', label: 'Pendidikan', icon: 'GraduationCap' },
  { id: 'kesehatan', label: 'Kesehatan', icon: 'HeartPulse' },
  { id: 'ruang-publik', label: 'Ruang Publik', icon: 'Trees' },
  { id: 'transportasi', label: 'Transportasi', icon: 'MapPin' },
  { id: 'keamanan', label: 'Keamanan', icon: 'ShieldCheck' }
]

export const faq = publicFaq
