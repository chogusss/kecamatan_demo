export type FacilityCoordinate = {
  lat: number
  lng: number
  source: string
  sourceUrl: string
}

// Reference positions, not surveyed entrance coordinates.
// Missing facilities must not be assigned invented positions.
export const facilityCoordinates: Partial<Record<string, FacilityCoordinate>> = {
  'kantor-cecamatan': {
    lat: -(6 + 20 / 60 + 41.47 / 3600),
    lng: 106 + 44 / 60 + 5.69 / 3600,
    source: 'Gazeter Republik Indonesia 2023, BIG',
    sourceUrl: 'https://sinar.big.go.id/assets/document/gazeter/gazeter_1703639768.pdf'
  },
  rsud: {
    lat: -6.339547,
    lng: 106.738496,
    source: 'Penelitian pemetaan rumah sakit, 2019',
    sourceUrl: 'https://repository.uinjkt.ac.id/dspace/bitstream/123456789/51584/1/PID6197713-paper155.pdf'
  },
  puskesmas: {
    lat: -(6 + 20 / 60 + 41.74 / 3600),
    lng: 106 + 44 / 60 + 8.38 / 3600,
    source: 'Pemetaan Fasilitas Kesehatan Kota Tangerang Selatan Berbasis Web GIS',
    sourceUrl: 'https://jurnaliptek.iti.ac.id/index.php/jii/article/download/49/14/77'
  },
  unpam: {
    lat: -6.34448,
    lng: 106.73705,
    source: 'OpenStreetMap via Mapcarta, Kampus Jalan Surya Kencana',
    sourceUrl: 'https://mapcarta.com/W162216830'
  },
  terminal: {
    lat: -6.358888,
    lng: 106.753310,
    source: 'Keputusan Menteri Perhubungan KM 175 Tahun 2019',
    sourceUrl: 'https://hubdat.kemenhub.go.id/id/bptd/banten/satuan-pelayanan/terminal-tipe-a-pondok-cabe/'
  },
  bandara: {
    lat: -(6 + 20 / 60 + 10 / 3600),
    lng: 106 + 45 / 60 + 53 / 3600,
    source: 'Direktorat Jenderal Perhubungan Udara, koordinat ARP',
    sourceUrl: 'https://hubud.kemenhub.go.id/bandara/482'
  }
}
