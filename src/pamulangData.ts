export const identity = {
  appName: 'Pamulang Digital',
  tagline: 'Pelayanan Mudah, Informasi Terbuka',
  districtName: 'Kecamatan Pamulang',
  city: 'Kota Tangerang Selatan',
  province: 'Banten',
  kemendagriCode: '36.74.06',
  bpsCode: '3674030',
  postalCodeRange: '15415–15418 / 15431–15438',
  establishmentBasis: 'Pemekaran dari Kecamatan Ciputat berdasarkan PP No. 3 Tahun 1992',
  officeAddress: 'Jl. Siliwangi No. 1, Pamulang Barat, Kecamatan Pamulang, Kota Tangerang Selatan, Banten 15417',
  officeMapUrl: 'https://maps.google.com/maps?cid=16426170484867970811',
  operatingHours: [
    { days: 'Senin – Kamis', hours: '07.30 – 16.00 WIB' },
    { days: 'Jumat', hours: '07.30 – 16.30 WIB' },
    { days: 'Sabtu – Minggu', hours: 'Tutup' }
  ],
  portals: [
    { label: 'SiPamor', url: 'https://pamor.tangerangselatankota.go.id' },
    { label: 'Disdukcapil Tangerang Selatan', url: 'https://disdukcapil.tangerangselatankota.go.id/' }
  ],
  disclaimer: 'Prototipe berdasarkan data publik yang diberikan. Validasi resmi diperlukan sebelum publikasi.'
}

export const media = [
  { id: 'logo', title: 'Lambang Kota Tangerang Selatan', url: 'https://upload.wikimedia.org/wikipedia/commons/6/6e/Lambang_Kota_Tangerang_Selatan.svg', source: 'https://id.wikipedia.org/wiki/Berkas:Lambang_Kota_Tangerang_Selatan.svg', usage: 'logo' },
  { id: 'office', title: 'Kantor Kecamatan Pamulang', url: 'https://tangerangekspres.disway.id/upload/de8defb0b5ef8b6058a6266bdf212431.jpeg', source: 'https://tangerangekspres.disway.id/tangerang-hub/read/34110/pemkot-tangsel-kaji-pemekaran-dua-kecamatan', usage: 'hero' },
  { id: 'park', title: 'Alun-Alun Pamulang', url: 'https://img.cnt.traveloka.com/tvlk/blog/2025/06/Sekilas-Tentang-Alun-Alun-Pamulang.jpg?tr=q-70,c-at_max,w-1000,h-600', source: 'https://www.traveloka.com/id-id/explore/destination/wisata-alun-alun-pamulang-trp/597692', usage: 'gallery' },
  { id: 'monument', title: 'Tugu Bundaran Pamulang', url: 'https://pict.sindonews.com/dyn/850/pena/news/2022/01/05/171/648327/begini-penampakan-tugu-pamulang-usai-diolokolok-netizen-kdn.jpg', source: 'https://daerah.sindonews.com/read/648327/171/begini-penampakan-tugu-pamulang-usai-diolok-olok-netizen-1641366105', usage: 'gallery' }
]

export const districtStatistics = {
  population: 339054,
  area: 26.82,
  density: 12642,
  villages: 8,
  elevation: 83,
  period: 'Semester I 2025 (penduduk) dan BPS 2024 (luas wilayah)',
  source: 'https://id.wikipedia.org/wiki/Pamulang,_Tangerang_Selatan',
  religion: [
    { label: 'Islam', value: 91.61 },
    { label: 'Protestan', value: 5.42 },
    { label: 'Katolik', value: 2.14 },
    { label: 'Buddha', value: 0.5 },
    { label: 'Hindu', value: 0.23 },
    { label: 'Konghucu', value: 0.1 }
  ],
  subDistricts: [
    { name: 'Pamulang Barat', area: 4.44, capital: true },
    { name: 'Pamulang Timur', area: 2.81, capital: false },
    { name: 'Pondok Benda', area: 4.13, capital: false },
    { name: 'Benda Baru', area: 2.88, capital: false },
    { name: 'Bambu Apus', area: null, capital: false },
    { name: 'Kedaung', area: null, capital: false },
    { name: 'Pondok Cabe Ilir', area: null, capital: false },
    { name: 'Pondok Cabe Udik', area: null, capital: false }
  ]
}
