import type {
  AppendPointOptions,
  CandlePoint,
  ChartPoint,
  ChartType,
  SetSeriesOptions,
  SetViewportOptions,
} from './definitions';

export const CHART_TYPES: ChartType[] = ['line', 'area', 'candlestick', 'bar', 'sparkline'];

export interface WebChartsController {
  applySetSeries(options: Omit<SetSeriesOptions, 'surfaceId'>): void;
  applyAppendPoint(options: Omit<AppendPointOptions, 'surfaceId'>): void;
  applySetViewport(options: Omit<SetViewportOptions, 'surfaceId'>): void;
  applyGenerateDemoData(count: number, chartType?: ChartType): number;
}

export interface PendingChartState {
  chartType?: ChartType;
  points?: ChartPoint[];
  candles?: CandlePoint[];
  accentHex?: string;
  showGrid?: boolean;
  zoom?: number;
  panOffset?: number;
}

const controllers = new Map<string, WebChartsController>();
const pendingStates = new Map<string, PendingChartState>();

export function registerWebChartsSurface(surfaceId: string, controller: WebChartsController): void {
  controllers.set(surfaceId, controller);
  const pending = pendingStates.get(surfaceId);
  if (pending) {
    pendingStates.delete(surfaceId);
    if (pending.points || pending.candles) {
      controller.applySetSeries({
        chartType: pending.chartType ?? 'area',
        points: pending.points ?? [],
        candles: pending.candles,
        accentHex: pending.accentHex,
        showGrid: pending.showGrid,
      });
    }
    if (pending.zoom !== undefined || pending.panOffset !== undefined) {
      controller.applySetViewport({
        zoom: pending.zoom,
        panOffset: pending.panOffset,
      });
    }
  }
}

export function unregisterWebChartsSurface(surfaceId: string): void {
  controllers.delete(surfaceId);
  pendingStates.delete(surfaceId);
}

export function getWebChartsSurface(surfaceId: string): WebChartsController | undefined {
  return controllers.get(surfaceId);
}

export function upsertPendingChartState(surfaceId: string, patch: Partial<PendingChartState>): void {
  const prev = pendingStates.get(surfaceId) ?? {};
  pendingStates.set(surfaceId, { ...prev, ...patch });
}

export function isChartType(value: string | null | undefined): value is ChartType {
  return Boolean(value && (CHART_TYPES as string[]).includes(value));
}

/**
 * Generates realistic multi-frequency market/telemetry points and OHLC candles.
 */
export function buildDemoChartData(count: number): { points: ChartPoint[]; candles: CandlePoint[] } {
  const safeCount = Math.max(32, Math.min(100_000, Math.round(count)));
  const points: ChartPoint[] = new Array(safeCount);
  const candles: CandlePoint[] = new Array(safeCount);

  const now = Date.now();
  const stepMs = 1000;
  let price = 148.5;
  let seed = 0x5f3759df;

  const nextRand = (): number => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 0xffffffff;
  };

  for (let i = 0; i < safeCount; i++) {
    const progress = i / safeCount;
    const trend = Math.sin(progress * Math.PI * 6.0) * 0.14 + Math.cos(progress * Math.PI * 19.0) * 0.09;
    const volatility = 0.45 + 0.55 * Math.abs(Math.sin(progress * Math.PI * 11.0));
    const shock = (nextRand() - 0.495) * 1.45 * volatility;
    const open = price;
    const close = Math.max(12, open + trend + shock);
    const wickUp = Math.abs(nextRand() * 0.85 * volatility);
    const wickDown = Math.abs(nextRand() * 0.85 * volatility);
    const high = Math.max(open, close) + wickUp;
    const low = Math.max(8, Math.min(open, close) - wickDown);
    const ts = now - (safeCount - i) * stepMs;

    points[i] = { value: close, timestamp: ts };
    candles[i] = { open, high, low, close, timestamp: ts, volume: Math.round(200 + nextRand() * 1800) };
    price = close;
  }

  return { points, candles };
}
