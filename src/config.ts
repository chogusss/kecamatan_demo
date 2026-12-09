export const DEMO_MODE = import.meta.env.VITE_DEMO_MODE !== 'false';

export const APP_CONFIG = Object.freeze({
  name: 'Pamulang Digital',
  institution: 'Kecamatan Pamulang',
  municipality: 'Kota Tangerang Selatan',
  province: 'Banten',
  demoMode: DEMO_MODE,
});
