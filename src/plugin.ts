import { registerPlugin } from '@capacitor/core';

import type { NativeChartsPlugin } from './definitions';

export const NativeCharts = registerPlugin<NativeChartsPlugin>('NativeCharts', {
  web: () => import('./web').then((m) => new m.NativeChartsWeb()),
});
