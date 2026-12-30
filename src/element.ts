import type { SurfaceTelemetry } from '@capgo/capacitor-native-surface';

import type {
  AppendPointOptions,
  ChartType,
  GenerateDemoDataOptions,
  GenerateDemoDataResult,
  SetSeriesOptions,
  SetViewportOptions,
} from './definitions';
import { NativeChartsSurface } from './native-charts-surface';
import { isChartType } from './web-registry';

function parseOptionalNumber(raw: string | null): number | undefined {
  if (raw === null || raw.trim() === '') return undefined;
  const val = Number(raw);
  return Number.isFinite(val) ? val : undefined;
}

function parseChartTypeAttribute(raw: string | null): ChartType {
  return isChartType(raw) ? raw : 'area';
}

function parseBooleanAttribute(el: HTMLElement, name: string, fallback: boolean): boolean {
  if (!el.hasAttribute(name)) return fallback;
  const raw = el.getAttribute(name);
  return raw !== 'false' && raw !== '0';
}

/**
 * Zero-framework Custom Element: `<native-charts-canvas chart-type="candlestick" demo-count="10000"></native-charts-canvas>`
 * Renders native GPU-accelerated charts inside a real DOM `<canvas>` with pinch-to-zoom,
 * crosshair scrubbing, live streaming ticks, and optional stacked alpha transparency.
 */
export class NativeChartsCanvasElement extends HTMLElement {
  private readonly canvas: HTMLCanvasElement;
  private surface: NativeChartsSurface | null = null;

  static get observedAttributes(): string[] {
    return [
      'chart-type',
      'accent',
      'show-grid',
      'alpha',
      'fps',
      'bitrate',
      'surface-id',
      'demo-count',
      'zoom',
      'pan-offset',
    ];
  }

  constructor() {
    super();
    const shadow = this.attachShadow({ mode: 'open' });
    const style = document.createElement('style');
    style.textContent = `
      :host {
        display: block;
        position: relative;
        overflow: hidden;
        touch-action: none;
      }
      canvas {
        display: block;
        width: 100%;
        height: 100%;
        touch-action: none;
      }
    `;
    this.canvas = document.createElement('canvas');
    shadow.append(style, this.canvas);
  }

  public get surfaceId(): string {
    return this.surface?.surfaceId ?? this.getAttribute('surface-id') ?? '';
  }

  connectedCallback(): void {
    void this.restart();
  }

  disconnectedCallback(): void {
    void this.surface?.stop();
    this.surface = null;
  }

  attributeChangedCallback(name: string, oldValue: string | null, newValue: string | null): void {
    if (!this.isConnected || oldValue === newValue) return;
    if (!this.surface) {
      void this.restart();
      return;
    }

    if (name === 'alpha' || name === 'fps' || name === 'bitrate' || name === 'surface-id') {
      void this.restart();
      return;
    }

    if (name === 'demo-count') {
      const count = parseOptionalNumber(newValue) ?? 10_000;
      void this.surface.generateDemoData({
        count,
        chartType: parseChartTypeAttribute(this.getAttribute('chart-type')),
      });
      return;
    }

    if (name === 'chart-type') {
      const nextType = parseChartTypeAttribute(newValue);
      void this.surface.sendCommand('setChartType', { chartType: nextType });
      return;
    }

    if (name === 'accent' || name === 'show-grid') {
      void this.surface.sendCommand('setAppearance', {
        accentHex: this.getAttribute('accent') || '#22d3ee',
        showGrid: String(parseBooleanAttribute(this, 'show-grid', true)),
      });
      return;
    }

    if (name === 'zoom' || name === 'pan-offset') {
      void this.surface.setViewport({
        zoom: parseOptionalNumber(this.getAttribute('zoom')),
        panOffset: parseOptionalNumber(this.getAttribute('pan-offset')),
      });
    }
  }

  public async restart(): Promise<void> {
    if (this.surface) {
      await this.surface.stop();
      this.surface = null;
    }

    this.surface = new NativeChartsSurface(this.canvas, {
      surfaceId: this.getAttribute('surface-id') || undefined,
      chartType: parseChartTypeAttribute(this.getAttribute('chart-type')),
      accentHex: this.getAttribute('accent') || '#22d3ee',
      showGrid: parseBooleanAttribute(this, 'show-grid', true),
      alpha: parseBooleanAttribute(this, 'alpha', false),
      demoCount: parseOptionalNumber(this.getAttribute('demo-count')) ?? 2000,
      zoom: parseOptionalNumber(this.getAttribute('zoom')) ?? 1,
      panOffset: parseOptionalNumber(this.getAttribute('pan-offset')) ?? 1,
      fps: parseOptionalNumber(this.getAttribute('fps')) ?? 60,
      bitrate: parseOptionalNumber(this.getAttribute('bitrate')) ?? 12_000_000,
      onTelemetry: (stats: SurfaceTelemetry) => {
        this.dispatchEvent(new CustomEvent('telemetry', { detail: stats }));
      },
      onError: (err: Error) => {
        this.dispatchEvent(new CustomEvent('surface-error', { detail: err }));
      },
    });

    await this.surface.start();
  }

  public async setSeries(options: Omit<SetSeriesOptions, 'surfaceId'>): Promise<void> {
    await this.surface?.setSeries(options);
  }

  public async appendPoint(options: Omit<AppendPointOptions, 'surfaceId'>): Promise<void> {
    await this.surface?.appendPoint(options);
  }

  public async setViewport(options: Omit<SetViewportOptions, 'surfaceId'>): Promise<void> {
    await this.surface?.setViewport(options);
  }

  public async generateDemoData(
    options: Omit<GenerateDemoDataOptions, 'surfaceId'> = {},
  ): Promise<GenerateDemoDataResult> {
    if (!this.surface) {
      return { count: 0 };
    }
    return this.surface.generateDemoData(options);
  }
}

/**
 * Registers the `<native-charts-canvas>` Custom Element if not already defined.
 */
export function defineNativeChartsElement(tagName = 'native-charts-canvas'): void {
  if (typeof customElements !== 'undefined' && !customElements.get(tagName)) {
    customElements.define(tagName, NativeChartsCanvasElement);
  }
}
