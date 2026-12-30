import type { SurfaceTelemetry } from '@capgo/capacitor-native-surface';

import type {
  AppendPointOptions,
  CandlePoint,
  ChartPoint,
  ChartType,
  SetSeriesOptions,
  SetViewportOptions,
} from './definitions';
import { buildDemoChartData } from './web-registry';

export interface WebChartsFallbackConfig {
  chartType: ChartType;
  accentHex: string;
  showGrid: boolean;
  alpha: boolean;
  demoCount?: number;
  zoom: number;
  panOffset: number;
}

interface ParsedRgb {
  r: number;
  g: number;
  b: number;
}

function parseHexColor(hex: string): ParsedRgb {
  const cleaned = hex.trim().replace(/^#/, '');
  if (cleaned.length === 6) {
    const num = Number.parseInt(cleaned, 16);
    if (Number.isFinite(num)) {
      return { r: (num >> 16) & 255, g: (num >> 8) & 255, b: num & 255 };
    }
  }
  if (cleaned.length === 3) {
    const r = Number.parseInt(cleaned[0] + cleaned[0], 16);
    const g = Number.parseInt(cleaned[1] + cleaned[1], 16);
    const b = Number.parseInt(cleaned[2] + cleaned[2], 16);
    if (Number.isFinite(r) && Number.isFinite(g) && Number.isFinite(b)) {
      return { r, g, b };
    }
  }
  return { r: 34, g: 211, b: 238 };
}

function clamp(value: number, minVal: number, maxVal: number): number {
  return Math.min(maxVal, Math.max(minVal, value));
}

function formatAxisValue(value: number): string {
  const abs = Math.abs(value);
  if (abs >= 1_000_000) return `${(value / 1_000_000).toFixed(2)}M`;
  if (abs >= 10_000) return `${(value / 1_000).toFixed(1)}k`;
  if (abs >= 100) return value.toFixed(1);
  return value.toFixed(2);
}

/**
 * Interactive 60 FPS Canvas2D fallback renderer for desktop browsers when running outside iOS/Android.
 * Supports min-max decimation for 10,000+ samples, all 5 chart types, crosshair scrub, pan, and zoom.
 */
export class WebChartsFallbackRenderer {
  private readonly canvas: HTMLCanvasElement;
  private readonly onTelemetry?: (stats: SurfaceTelemetry) => void;

  private chartType: ChartType;
  private accentHex: string;
  private showGrid: boolean;
  private alpha: boolean;
  private zoom: number;
  private panOffset: number;

  private points: ChartPoint[] = [];
  private candles: CandlePoint[] = [];

  private rafId: number | null = null;
  private resizeObserver: ResizeObserver | null = null;
  private cleanupInput: (() => void) | null = null;
  private running = false;

  private scrubActive = false;
  private scrubNormX = 0.5;
  private frameSeq = 0;
  private frameCount = 0;
  private lastStatsTime = 0;

  constructor(
    canvas: HTMLCanvasElement,
    config: WebChartsFallbackConfig,
    onTelemetry?: (stats: SurfaceTelemetry) => void,
  ) {
    this.canvas = canvas;
    this.onTelemetry = onTelemetry;
    this.chartType = config.chartType;
    this.accentHex = config.accentHex;
    this.showGrid = config.showGrid;
    this.alpha = config.alpha;
    this.zoom = clamp(config.zoom, 1, 64);
    this.panOffset = clamp(config.panOffset, 0, 1);

    const demo = buildDemoChartData(config.demoCount ?? 2000);
    this.points = demo.points;
    this.candles = demo.candles;
  }

  public start(): void {
    if (this.running) return;
    this.running = true;
    this.lastStatsTime = performance.now();
    this.syncCanvasSize();
    this.attachInputListeners();

    if (typeof ResizeObserver !== 'undefined') {
      this.resizeObserver = new ResizeObserver(() => {
        this.syncCanvasSize();
      });
      this.resizeObserver.observe(this.canvas);
    }

    const tick = (): void => {
      if (!this.running) return;
      this.renderFrame();
      this.recordTelemetry();
      this.rafId = requestAnimationFrame(tick);
    };
    this.rafId = requestAnimationFrame(tick);
  }

  public stop(): void {
    this.running = false;
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    this.resizeObserver?.disconnect();
    this.resizeObserver = null;
    this.cleanupInput?.();
    this.cleanupInput = null;
  }

  public setSeries(options: Omit<SetSeriesOptions, 'surfaceId'>): void {
    this.chartType = options.chartType;
    this.points = options.points.map((p) => ({ ...p }));
    if (options.candles && options.candles.length > 0) {
      this.candles = options.candles.map((c) => ({ ...c }));
    } else {
      this.candles = this.deriveCandlesFromPoints(this.points);
    }
    if (options.accentHex) {
      this.accentHex = options.accentHex;
    }
    if (options.showGrid !== undefined) {
      this.showGrid = options.showGrid;
    }
  }

  public appendPoint(options: Omit<AppendPointOptions, 'surfaceId'>): void {
    const ts = options.timestamp ?? Date.now();
    const prev = this.points.length > 0 ? this.points[this.points.length - 1].value : options.value;
    this.points.push({ value: options.value, timestamp: ts });

    const open = options.open ?? prev;
    const close = options.close ?? options.value;
    const high = options.high ?? Math.max(open, close);
    const low = options.low ?? Math.min(open, close);
    this.candles.push({ open, high, low, close, timestamp: ts });

    const maxPoints = 100_000;
    if (this.points.length > maxPoints) {
      this.points.shift();
    }
    if (this.candles.length > maxPoints) {
      this.candles.shift();
    }
  }

  public setViewport(options: Omit<SetViewportOptions, 'surfaceId'>): void {
    if (options.zoom !== undefined && Number.isFinite(options.zoom)) {
      this.zoom = clamp(options.zoom, 1, 64);
    }
    if (options.panOffset !== undefined && Number.isFinite(options.panOffset)) {
      this.panOffset = clamp(options.panOffset, 0, 1);
    }
  }

  public generateDemoData(count: number, chartType?: ChartType): number {
    const demo = buildDemoChartData(count);
    this.points = demo.points;
    this.candles = demo.candles;
    if (chartType) {
      this.chartType = chartType;
    }
    this.zoom = 1;
    this.panOffset = 1;
    return this.points.length;
  }

  private deriveCandlesFromPoints(pts: ChartPoint[]): CandlePoint[] {
    const out: CandlePoint[] = new Array(pts.length);
    for (let i = 0; i < pts.length; i++) {
      const val = pts[i].value;
      const open = i > 0 ? pts[i - 1].value : val;
      const spread = Math.max(Math.abs(val - open) * 0.35, Math.abs(val) * 0.002, 0.05);
      out[i] = {
        open,
        close: val,
        high: Math.max(open, val) + spread,
        low: Math.min(open, val) - spread,
        timestamp: pts[i].timestamp,
      };
    }
    return out;
  }

  private syncCanvasSize(): void {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const rect = this.canvas.getBoundingClientRect();
    const width = Math.max(128, Math.round((rect.width || 360) * dpr));
    const height = Math.max(96, Math.round((rect.height || 240) * dpr));
    if (this.canvas.width !== width || this.canvas.height !== height) {
      this.canvas.width = width;
      this.canvas.height = height;
    }
  }

  private attachInputListeners(): void {
    const pointers = new Map<number, { x: number; y: number }>();
    let pinchStartDist = 0;
    let pinchStartZoom = 1;
    let lastPanX = 0;

    const toNorm = (e: PointerEvent): { x: number; y: number } => {
      const r = this.canvas.getBoundingClientRect();
      return {
        x: r.width > 0 ? clamp((e.clientX - r.left) / r.width, 0, 1) : 0.5,
        y: r.height > 0 ? clamp((e.clientY - r.top) / r.height, 0, 1) : 0.5,
      };
    };

    const onDown = (e: PointerEvent): void => {
      const p = toNorm(e);
      pointers.set(e.pointerId, p);
      lastPanX = p.x;
      if (pointers.size === 2) {
        const pts = Array.from(pointers.values());
        pinchStartDist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
        pinchStartZoom = this.zoom;
        this.scrubActive = false;
      } else {
        this.scrubActive = true;
        this.scrubNormX = p.x;
      }
    };

    const onMove = (e: PointerEvent): void => {
      if (!pointers.has(e.pointerId)) return;
      const p = toNorm(e);
      pointers.set(e.pointerId, p);

      if (pointers.size === 2 && pinchStartDist > 0.01) {
        const pts = Array.from(pointers.values());
        const dist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
        this.zoom = clamp(pinchStartZoom * (dist / pinchStartDist), 1, 64);
      } else if (e.shiftKey && this.zoom > 1.01) {
        const dx = p.x - lastPanX;
        this.panOffset = clamp(this.panOffset - dx / Math.max(1, this.zoom - 1), 0, 1);
      } else {
        this.scrubActive = true;
        this.scrubNormX = p.x;
      }
      lastPanX = p.x;
    };

    const onUp = (e: PointerEvent): void => {
      pointers.delete(e.pointerId);
      if (pointers.size === 0) {
        this.scrubActive = false;
      }
    };

    const onWheel = (e: WheelEvent): void => {
      e.preventDefault();
      if (Math.abs(e.deltaX) > Math.abs(e.deltaY) && this.zoom > 1.01) {
        this.panOffset = clamp(this.panOffset + e.deltaX * 0.0015, 0, 1);
      } else {
        const factor = e.deltaY < 0 ? 1.15 : 0.87;
        this.zoom = clamp(this.zoom * factor, 1, 64);
      }
    };

    this.canvas.addEventListener('pointerdown', onDown);
    this.canvas.addEventListener('pointermove', onMove);
    this.canvas.addEventListener('pointerup', onUp);
    this.canvas.addEventListener('pointercancel', onUp);
    this.canvas.addEventListener('wheel', onWheel, { passive: false });

    this.cleanupInput = () => {
      this.canvas.removeEventListener('pointerdown', onDown);
      this.canvas.removeEventListener('pointermove', onMove);
      this.canvas.removeEventListener('pointerup', onUp);
      this.canvas.removeEventListener('pointercancel', onUp);
      this.canvas.removeEventListener('wheel', onWheel);
    };
  }

  private visibleRange(total: number): { startIdx: number; endIdx: number } {
    if (total <= 1) return { startIdx: 0, endIdx: total };
    const visibleCount = Math.max(8, Math.min(total, Math.round(total / this.zoom)));
    const maxStart = Math.max(0, total - visibleCount);
    const startIdx = Math.round(maxStart * this.panOffset);
    return { startIdx, endIdx: Math.min(total, startIdx + visibleCount) };
  }

  private renderFrame(): void {
    const ctx = this.canvas.getContext('2d', { alpha: true });
    if (!ctx) return;

    const w = this.canvas.width;
    const h = this.canvas.height;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);

    ctx.clearRect(0, 0, w, h);
    if (!this.alpha) {
      const bg = ctx.createLinearGradient(0, 0, 0, h);
      bg.addColorStop(0, '#070d19');
      bg.addColorStop(1, '#0b1324');
      ctx.fillStyle = bg;
      ctx.fillRect(0, 0, w, h);
    }

    const isSparkline = this.chartType === 'sparkline';
    const padLeft = isSparkline ? 8 * dpr : 14 * dpr;
    const padRight = isSparkline ? 8 * dpr : 64 * dpr;
    const padTop = isSparkline ? 8 * dpr : 22 * dpr;
    const padBottom = isSparkline ? 8 * dpr : 24 * dpr;
    const plotW = Math.max(16, w - padLeft - padRight);
    const plotH = Math.max(16, h - padTop - padBottom);

    const isCandle = this.chartType === 'candlestick';
    const total = isCandle ? this.candles.length : this.points.length;
    if (total < 2) {
      this.frameSeq += 1;
      return;
    }

    const { startIdx, endIdx } = this.visibleRange(total);
    const visibleLen = Math.max(1, endIdx - startIdx);

    let minVal = Number.POSITIVE_INFINITY;
    let maxVal = Number.NEGATIVE_INFINITY;
    if (isCandle) {
      for (let i = startIdx; i < endIdx; i++) {
        const c = this.candles[i];
        if (c.low < minVal) minVal = c.low;
        if (c.high > maxVal) maxVal = c.high;
      }
    } else {
      for (let i = startIdx; i < endIdx; i++) {
        const v = this.points[i].value;
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
    }

    if (!Number.isFinite(minVal) || !Number.isFinite(maxVal)) {
      return;
    }
    const rawSpan = maxVal - minVal;
    const padSpan = rawSpan > 1e-6 ? rawSpan * 0.08 : Math.max(1, Math.abs(maxVal) * 0.05);
    const yMin = minVal - padSpan;
    const yMax = maxVal + padSpan;
    const yRange = Math.max(1e-6, yMax - yMin);

    const valueToY = (v: number): number => padTop + plotH - ((v - yMin) / yRange) * plotH;
    const rgb = parseHexColor(this.accentHex);

    if (this.showGrid && !isSparkline) {
      this.drawGrid(ctx, padLeft, padTop, plotW, plotH, yMin, yMax, dpr);
    }

    if (this.chartType === 'candlestick') {
      this.drawCandlesticks(ctx, startIdx, endIdx, padLeft, plotW, valueToY, dpr);
    } else if (this.chartType === 'bar') {
      this.drawBars(ctx, startIdx, endIdx, padLeft, padTop, plotW, plotH, valueToY, rgb, dpr);
    } else {
      this.drawLineOrArea(ctx, startIdx, endIdx, padLeft, padTop, plotW, plotH, valueToY, rgb, dpr);
    }

    // Latest value badge on right axis
    if (!isSparkline) {
      const latestVal = isCandle ? this.candles[endIdx - 1].close : this.points[endIdx - 1].value;
      const latestY = valueToY(latestVal);
      this.drawLivePriceTag(ctx, padLeft, plotW, latestY, latestVal, rgb, dpr);
    }

    // Crosshair scrub overlay
    if (this.scrubActive && !isSparkline) {
      const relX = clamp((this.scrubNormX * w - padLeft) / plotW, 0, 1);
      const sampleIdx = clamp(startIdx + Math.round(relX * (visibleLen - 1)), startIdx, endIdx - 1);
      const px = padLeft + ((sampleIdx - startIdx) / Math.max(1, visibleLen - 1)) * plotW;
      const val = isCandle ? this.candles[sampleIdx].close : this.points[sampleIdx].value;
      const py = valueToY(val);
      this.drawCrosshair(ctx, px, py, padLeft, padTop, plotW, plotH, val, sampleIdx, rgb, dpr);
    }
    this.frameSeq += 1;
  }

  private drawGrid(
    ctx: CanvasRenderingContext2D,
    padLeft: number,
    padTop: number,
    plotW: number,
    plotH: number,
    yMin: number,
    yMax: number,
    dpr: number,
  ): void {
    ctx.save();
    ctx.strokeStyle = 'rgba(148, 163, 184, 0.14)';
    ctx.lineWidth = Math.max(1, dpr * 0.75);
    ctx.font = `${Math.round(10.5 * dpr)}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    ctx.fillStyle = 'rgba(148, 163, 184, 0.78)';
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';

    const rows = 4;
    for (let i = 0; i <= rows; i++) {
      const t = i / rows;
      const y = Math.round(padTop + t * plotH) + 0.5;
      ctx.beginPath();
      ctx.moveTo(padLeft, y);
      ctx.lineTo(padLeft + plotW, y);
      ctx.stroke();

      const val = yMax - t * (yMax - yMin);
      ctx.fillText(formatAxisValue(val), padLeft + plotW + 6 * dpr, y);
    }

    const cols = 4;
    for (let i = 1; i < cols; i++) {
      const x = Math.round(padLeft + (i / cols) * plotW) + 0.5;
      ctx.beginPath();
      ctx.moveTo(x, padTop);
      ctx.lineTo(x, padTop + plotH);
      ctx.stroke();
    }
    ctx.restore();
  }

  private drawLineOrArea(
    ctx: CanvasRenderingContext2D,
    startIdx: number,
    endIdx: number,
    padLeft: number,
    padTop: number,
    plotW: number,
    plotH: number,
    valueToY: (v: number) => number,
    rgb: ParsedRgb,
    dpr: number,
  ): void {
    const visibleLen = endIdx - startIdx;
    const maxBuckets = Math.max(32, Math.floor(plotW));
    const coords: { x: number; y: number }[] = [];

    if (visibleLen <= maxBuckets * 2) {
      for (let i = startIdx; i < endIdx; i++) {
        const x = padLeft + ((i - startIdx) / Math.max(1, visibleLen - 1)) * plotW;
        coords.push({ x, y: valueToY(this.points[i].value) });
      }
    } else {
      // Min-max decimation preserves every spike across 10,000+ samples
      const bucketSize = visibleLen / maxBuckets;
      for (let b = 0; b < maxBuckets; b++) {
        const bStart = startIdx + Math.floor(b * bucketSize);
        const bEnd = Math.min(endIdx, startIdx + Math.floor((b + 1) * bucketSize));
        let lo = Number.POSITIVE_INFINITY;
        let hi = Number.NEGATIVE_INFINITY;
        let loIdx = bStart;
        let hiIdx = bStart;
        for (let i = bStart; i < bEnd; i++) {
          const v = this.points[i].value;
          if (v < lo) {
            lo = v;
            loIdx = i;
          }
          if (v > hi) {
            hi = v;
            hiIdx = i;
          }
        }
        const x = padLeft + ((b + 0.5) / maxBuckets) * plotW;
        if (loIdx <= hiIdx) {
          coords.push({ x, y: valueToY(lo) });
          coords.push({ x, y: valueToY(hi) });
        } else {
          coords.push({ x, y: valueToY(hi) });
          coords.push({ x, y: valueToY(lo) });
        }
      }
    }

    if (coords.length < 2) return;

    ctx.save();
    if (this.chartType === 'area') {
      ctx.beginPath();
      ctx.moveTo(coords[0].x, padTop + plotH);
      for (const pt of coords) {
        ctx.lineTo(pt.x, pt.y);
      }
      ctx.lineTo(coords[coords.length - 1].x, padTop + plotH);
      ctx.closePath();

      const grad = ctx.createLinearGradient(0, padTop, 0, padTop + plotH);
      grad.addColorStop(0, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.42)`);
      grad.addColorStop(1, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.02)`);
      ctx.fillStyle = grad;
      ctx.fill();
    }

    ctx.beginPath();
    ctx.moveTo(coords[0].x, coords[0].y);
    for (let i = 1; i < coords.length; i++) {
      ctx.lineTo(coords[i].x, coords[i].y);
    }
    ctx.strokeStyle = `rgb(${rgb.r}, ${rgb.g}, ${rgb.b})`;
    ctx.lineWidth = (this.chartType === 'sparkline' ? 1.8 : 2.1) * dpr;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.stroke();

    // Subtle glowing tip dot on the latest point
    const last = coords[coords.length - 1];
    ctx.beginPath();
    ctx.arc(last.x, last.y, 4 * dpr, 0, Math.PI * 2);
    ctx.fillStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.35)`;
    ctx.fill();
    ctx.beginPath();
    ctx.arc(last.x, last.y, 2.2 * dpr, 0, Math.PI * 2);
    ctx.fillStyle = '#ffffff';
    ctx.fill();
    ctx.restore();
  }

  private drawCandlesticks(
    ctx: CanvasRenderingContext2D,
    startIdx: number,
    endIdx: number,
    padLeft: number,
    plotW: number,
    valueToY: (v: number) => number,
    dpr: number,
  ): void {
    const visibleLen = endIdx - startIdx;
    const maxBars = Math.max(12, Math.min(180, Math.floor(plotW / (6 * dpr))));
    const step = Math.max(1, visibleLen / maxBars);
    const barCount = Math.max(1, Math.min(visibleLen, Math.floor(visibleLen / step)));
    const slotW = plotW / barCount;
    const bodyW = Math.max(2 * dpr, slotW * 0.64);

    ctx.save();
    for (let b = 0; b < barCount; b++) {
      const s0 = startIdx + Math.floor(b * step);
      const s1 = Math.min(endIdx, Math.max(s0 + 1, startIdx + Math.floor((b + 1) * step)));
      const open = this.candles[s0].open;
      const close = this.candles[s1 - 1].close;
      let high = Number.NEGATIVE_INFINITY;
      let low = Number.POSITIVE_INFINITY;
      for (let i = s0; i < s1; i++) {
        if (this.candles[i].high > high) high = this.candles[i].high;
        if (this.candles[i].low < low) low = this.candles[i].low;
      }

      const cx = padLeft + (b + 0.5) * slotW;
      const yHigh = valueToY(high);
      const yLow = valueToY(low);
      const yOpen = valueToY(open);
      const yClose = valueToY(close);
      const bullish = close >= open;
      const color = bullish ? '#10b981' : '#f43f5e';

      ctx.strokeStyle = color;
      ctx.lineWidth = Math.max(1, 1.25 * dpr);
      ctx.beginPath();
      ctx.moveTo(cx, yHigh);
      ctx.lineTo(cx, yLow);
      ctx.stroke();

      const top = Math.min(yOpen, yClose);
      const bodyH = Math.max(1.5 * dpr, Math.abs(yClose - yOpen));
      ctx.fillStyle = color;
      ctx.fillRect(cx - bodyW * 0.5, top, bodyW, bodyH);
    }
    ctx.restore();
  }

  private drawBars(
    ctx: CanvasRenderingContext2D,
    startIdx: number,
    endIdx: number,
    padLeft: number,
    padTop: number,
    plotW: number,
    plotH: number,
    valueToY: (v: number) => number,
    rgb: ParsedRgb,
    dpr: number,
  ): void {
    const visibleLen = endIdx - startIdx;
    const maxBars = Math.max(12, Math.min(160, Math.floor(plotW / (6 * dpr))));
    const step = Math.max(1, visibleLen / maxBars);
    const barCount = Math.max(1, Math.min(visibleLen, Math.floor(visibleLen / step)));
    const slotW = plotW / barCount;
    const barW = Math.max(2 * dpr, slotW * 0.68);
    const bottomY = padTop + plotH;

    ctx.save();
    const grad = ctx.createLinearGradient(0, padTop, 0, bottomY);
    grad.addColorStop(0, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.95)`);
    grad.addColorStop(1, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.28)`);
    ctx.fillStyle = grad;

    for (let b = 0; b < barCount; b++) {
      const s0 = startIdx + Math.floor(b * step);
      const s1 = Math.min(endIdx, Math.max(s0 + 1, startIdx + Math.floor((b + 1) * step)));
      let sum = 0;
      for (let i = s0; i < s1; i++) {
        sum += this.points[i].value;
      }
      const avg = sum / (s1 - s0);
      const y = valueToY(avg);
      const x = padLeft + (b + 0.5) * slotW - barW * 0.5;
      ctx.fillRect(x, y, barW, Math.max(2 * dpr, bottomY - y));
    }
    ctx.restore();
  }

  private drawLivePriceTag(
    ctx: CanvasRenderingContext2D,
    padLeft: number,
    plotW: number,
    latestY: number,
    value: number,
    rgb: ParsedRgb,
    dpr: number,
  ): void {
    ctx.save();
    ctx.setLineDash([4 * dpr, 4 * dpr]);
    ctx.strokeStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.45)`;
    ctx.lineWidth = 1 * dpr;
    ctx.beginPath();
    ctx.moveTo(padLeft, latestY);
    ctx.lineTo(padLeft + plotW, latestY);
    ctx.stroke();
    ctx.setLineDash([]);

    const pillX = padLeft + plotW + 3 * dpr;
    const pillW = 56 * dpr;
    const pillH = 18 * dpr;
    ctx.fillStyle = `rgb(${rgb.r}, ${rgb.g}, ${rgb.b})`;
    ctx.fillRect(pillX, latestY - pillH * 0.5, pillW, pillH);

    ctx.fillStyle = '#06101f';
    ctx.font = `bold ${Math.round(10 * dpr)}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';
    ctx.fillText(formatAxisValue(value), pillX + 4 * dpr, latestY);
    ctx.restore();
  }

  private drawCrosshair(
    ctx: CanvasRenderingContext2D,
    px: number,
    py: number,
    padLeft: number,
    padTop: number,
    plotW: number,
    plotH: number,
    value: number,
    sampleIdx: number,
    rgb: ParsedRgb,
    dpr: number,
  ): void {
    ctx.save();
    ctx.strokeStyle = 'rgba(226, 232, 240, 0.55)';
    ctx.lineWidth = 1 * dpr;
    ctx.setLineDash([3 * dpr, 3 * dpr]);
    ctx.beginPath();
    ctx.moveTo(px, padTop);
    ctx.lineTo(px, padTop + plotH);
    ctx.moveTo(padLeft, py);
    ctx.lineTo(padLeft + plotW, py);
    ctx.stroke();
    ctx.setLineDash([]);

    ctx.beginPath();
    ctx.arc(px, py, 5 * dpr, 0, Math.PI * 2);
    ctx.fillStyle = `rgb(${rgb.r}, ${rgb.g}, ${rgb.b})`;
    ctx.fill();
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 1.5 * dpr;
    ctx.stroke();

    const label = `#${sampleIdx}  ${formatAxisValue(value)}`;
    ctx.font = `600 ${Math.round(11 * dpr)}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    const textW = ctx.measureText(label).width;
    const boxW = textW + 16 * dpr;
    const boxH = 22 * dpr;
    const boxX = clamp(px - boxW * 0.5, padLeft + 4 * dpr, padLeft + plotW - boxW - 4 * dpr);
    const boxY = Math.max(padTop + 4 * dpr, py - boxH - 12 * dpr);

    ctx.fillStyle = 'rgba(15, 23, 42, 0.92)';
    ctx.strokeStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.75)`;
    ctx.lineWidth = 1 * dpr;
    ctx.fillRect(boxX, boxY, boxW, boxH);
    ctx.strokeRect(boxX, boxY, boxW, boxH);

    ctx.fillStyle = '#f8fafc';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(label, boxX + boxW * 0.5, boxY + boxH * 0.5);
    ctx.restore();
  }

  private recordTelemetry(): void {
    this.frameCount += 1;
    const now = performance.now();
    const dt = now - this.lastStatsTime;
    if (dt >= 500) {
      const fps = Math.round((this.frameCount / (dt / 1000)) * 10) / 10;
      this.onTelemetry?.({
        fps,
        nativeEncodeMs: 0,
        webDecodeMs: 0,
        bitrateMbps: 0,
        frameSeq: this.frameSeq,
        droppedFrames: 0,
        width: this.canvas.width,
        height: this.canvas.height,
        stackedAlpha: this.alpha,
        rendererMode: 'web-fallback',
        codec: 'web-canvas2d-charts',
      });
      this.frameCount = 0;
      this.lastStatsTime = now;
    }
  }
}
