export const publicServices = [
  { id: 'pindah-datang', title: 'Surat Keterangan Pindah Datang', category: 'Kependudukan', description: 'Informasi administrasi kepindahan penduduk masuk ke wilayah Kecamatan Pamulang.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'Users' },
  { id: 'pindah-keluar', title: 'Surat Keterangan Pindah Keluar', category: 'Kependudukan', description: 'Informasi pengurusan administrasi pindah domisili keluar dari Kecamatan Pamulang.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'MapPin' },
  { id: 'domisili-usaha', title: 'Keterangan Domisili Usaha', category: 'Usaha', description: 'Informasi layanan keterangan domisili bagi pelaku UMKM dan badan usaha.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'Store' },
  { id: 'domisili-yayasan', title: 'Keterangan Domisili Yayasan', category: 'Administrasi', description: 'Informasi administrasi domisili yayasan, organisasi, dan lembaga.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'Building' },
  { id: 'dispensasi-nikah', title: 'Surat Dispensasi Nikah', category: 'Administrasi', description: 'Informasi dispensasi administrasi pernikahan sesuai kewenangan dan ketentuan yang berlaku.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'HeartHandshake' },
  { id: 'keterangan-waris', title: 'Surat Keterangan Waris', category: 'Administrasi', description: 'Informasi layanan legalisasi dan keterangan ahli waris sesuai kewenangan.', channel: 'SiPamor', externalUrl: 'https://pamor.tangerangselatankota.go.id', icon: 'FileText' },
  { id: 'adminduk', title: 'KTP-el, KK & Pencatatan Sipil', category: 'Kependudukan', description: 'Akses informasi administrasi kependudukan melalui Disdukcapil Kota Tangerang Selatan.', channel: 'Disdukcapil Tangsel', externalUrl: 'https://disdukcapil.tangerangselatankota.go.id/', icon: 'FileClock' },
  { id: 'pengaduan', title: 'Pengaduan & Bantuan Warga', category: 'Pengaduan', description: 'Informasi saluran pengaduan lingkungan, pelayanan publik, dan bantuan darurat. Gunakan kanal sesuai jenis laporan.', channel: 'Kanal pemerintah terkait', externalUrl: '', icon: 'MessageSquareWarning' }
]

export const leadership = {
  camat: {
    name: 'H. Mamat, S.E., M.M.',
    role: 'Camat Pamulang',
    effectiveSince: '2026-07-28',
    predecessor: 'H. Mukroni, S.E., M.Si., Kp.',
    priorities: [
      'Peningkatan akses pelayanan publik dan layanan keliling di delapan kelurahan.',
      'Penataan jalan, drainase, penerangan jalan umum, dan pengelolaan sampah.',
      'Koordinasi bersama RT/RW, tokoh masyarakat, UMKM, dan generasi muda.'
    ],
    sourceUrl: 'https://kamarberita.id/h-mamat-s-e-mm-mengawali-tugas-sebagai-camat-pamulang-siap-melayani-dengan-hati-dan-membangun-bersama-masyarakat/'
  },
  secretary: {
    name: 'H. Ade Heri Sutiawan, S.E., M.M.',
    role: 'Sekretaris Kecamatan Pamulang',
    effectiveSince: '2026-07-28',
    sourceUrl: 'https://bantenone.com/h-mamat-se-m-m-resmi-menjabat-camat-di-kecamatan-pamulang-didampingi-h-ade-heri-sutiawan-se-m-m/'
  },
  note: 'Profil dan prioritas kerja berdasarkan sumber berita dalam data yang diberikan. Identitas pejabat, foto, sambutan resmi, serta informasi layanan perlu dikonfirmasi sebelum publikasi.'
}

export const publicFaq = [
  { question: 'Kapan jam operasional Kantor Kecamatan Pamulang?', answer: 'Berdasarkan data referensi, Senin sampai Kamis pukul 07.30–16.00 WIB dan Jumat pukul 07.30–16.30 WIB. Sabtu dan Minggu tutup. Konfirmasikan jadwal terbaru sebelum berkunjung.' },
  { question: 'Layanan administrasi apa saja yang tersedia secara online?', answer: 'Data referensi mencantumkan layanan pindah datang, pindah keluar, domisili usaha, domisili yayasan, dispensasi nikah, dan keterangan waris melalui SiPamor. Periksa ketersediaan serta persyaratan terbaru melalui portal terkait.' },
  { question: 'Apa saja kelurahan di Kecamatan Pamulang?', answer: 'Pamulang Barat, Pamulang Timur, Pondok Benda, Benda Baru, Bambu Apus, Kedaung, Pondok Cabe Ilir, dan Pondok Cabe Udik.' },
  { question: 'Bagaimana cara mengurus KTP dan kartu keluarga?', answer: 'Akses informasi persyaratan dan prosedur melalui portal Disdukcapil Kota Tangerang Selatan.' },
  { question: 'Apakah Pamulang Digital menerbitkan dokumen resmi?', answer: 'Tidak. Portal ini merupakan prototipe pusat informasi yang mengarahkan masyarakat menuju layanan pemerintah terkait.' },
  { question: 'Apakah informasi anggaran sudah merupakan data resmi?', answer: 'Belum. Anggaran dan agenda yang belum tersedia menggunakan data simulasi dengan penanda yang jelas.' },
  { question: 'Apakah data pribadi saya disimpan?', answer: 'Landing page ini tidak meminta NIK, nomor KK, dokumen kependudukan, maupun informasi pribadi warga.' },
  { question: 'Bagaimana menghubungi kantor kecamatan?', answer: 'Kantor Kecamatan Pamulang beralamat di Jalan Siliwangi No. 1, Pamulang Barat, Kota Tangerang Selatan. Gunakan informasi lokasi dan kanal kontak yang tersedia serta konfirmasikan informasi sebelum berkunjung.' }
]
