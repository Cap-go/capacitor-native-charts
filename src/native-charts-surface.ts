import { Capacitor } from '@capacitor/core';
import {
  NativeSurfaceClient,
  type SendSurfaceCommandResult,
  type SurfaceTelemetry,
} from '@capgo/capacitor-native-surface';

import type {
  AppendPointOptions,
  ChartType,
  GenerateDemoDataOptions,
  GenerateDemoDataResult,
  SetSeriesOptions,
  SetViewportOptions,
} from './definitions';
import { NativeCharts } from './plugin';
import { WebChartsFallbackRenderer } from './web-charts-renderer';
import { registerWebChartsSurface, unregisterWebChartsSurface } from './web-registry';

/**
 * Configuration options for `NativeChartsSurface`.
 */
export interface NativeChartsSurfaceOptions {
  /**
   * Optional unique surface identifier. Generated automatically if omitted.
   */
  surfaceId?: string;
  /**
   * Initial chart visualization style.
   *
   * @default 'area'
   */
  chartType?: ChartType;
  /**
   * Primary series accent color in hex format.
   *
   * @default '#22d3ee'
   */
  accentHex?: string;
  /**
   * Show background gridlines and Y-axis value labels.
   *
   * @default true
   */
  showGrid?: boolean;
  /**
   * Enable stacked RGB+Alpha transparency so the chart floats over custom HTML/CSS backgrounds.
   *
   * @default false
   */
  alpha?: boolean;
  /**
   * Optional number of synthetic demo points to generate immediately on startup.
   *
   * @default 2000
   */
  demoCount?: number;
  /**
   * Initial horizontal zoom factor (`1.0` shows the full series).
   *
   * @default 1
   */
  zoom?: number;
  /**
   * Initial normalized horizontal pan offset in `[0, 1]`.
   *
   * @default 1
   */
  panOffset?: number;
  /**
   * Target frames per second (up to 120 on ProMotion displays).
   *
   * @default 60
   */
  fps?: number;
  /**
   * Hardware H.264 target bitrate in bits/sec.
   *
   * @default 12000000
   */
  bitrate?: number;
  /**
   * Explicit logical output width in physical pixels.
   */
  width?: number;
  /**
   * Explicit logical output height in physical pixels.
   */
  height?: number;
  /**
   * Prefer running WebSocket + WebCodecs + WebGL2 inside an OffscreenCanvas Worker.
   *
   * @default true
   */
  useWorker?: boolean;
  /**
   * Forward pointer scrub, drag, and pinch-to-zoom events to native.
   *
   * @default true
   */
  forwardInput?: boolean;
  /**
   * Automatically resize the native stream when canvas CSS dimensions change.
   *
   * @default true
   */
  autoResize?: boolean;
  /**
   * Called ~2x/sec with live FPS and native encode/WebCodecs decode telemetry.
   */
  onTelemetry?: (stats: SurfaceTelemetry) => void;
  /**
   * Called on unrecoverable transport or decoder error.
   */
  onError?: (error: Error) => void;
}

/**
 * High-level chart surface binding a DOM `<canvas>` to the `native-charts` Mode A GPU producer
 * on iOS and Android, with a smooth Canvas2D decimated fallback on desktop browsers.
 */
export class NativeChartsSurface {
  public readonly surfaceId: string;
  private readonly canvas: HTMLCanvasElement;
  private readonly options: NativeChartsSurfaceOptions;

  private client: NativeSurfaceClient | null = null;
  private webRenderer: WebChartsFallbackRenderer | null = null;
  private started = false;

  constructor(canvas: HTMLCanvasElement, options: NativeChartsSurfaceOptions = {}) {
    this.canvas = canvas;
    this.options = options;
    this.surfaceId = options.surfaceId ?? `nchart_${Math.random().toString(36).slice(2, 10)}`;
  }

  public async start(): Promise<void> {
    if (this.started) return;
    this.started = true;

    const chartType = this.options.chartType ?? 'area';
    const accentHex = this.options.accentHex ?? '#22d3ee';
    const showGrid = this.options.showGrid ?? true;
    const alpha = this.options.alpha ?? false;
    const zoom = this.options.zoom ?? 1;
    const panOffset = this.options.panOffset ?? 1;
    const demoCount = this.options.demoCount ?? 2000;

    if (!Capacitor.isNativePlatform()) {
      const renderer = new WebChartsFallbackRenderer(
        this.canvas,
        {
          chartType,
          accentHex,
          showGrid,
          alpha,
          demoCount,
          zoom,
          panOffset,
        },
        this.options.onTelemetry,
      );
      this.webRenderer = renderer;
      registerWebChartsSurface(this.surfaceId, {
        applySetSeries: (opts) => renderer.setSeries(opts),
        applyAppendPoint: (opts) => renderer.appendPoint(opts),
        applySetViewport: (opts) => renderer.setViewport(opts),
        applyGenerateDemoData: (count, type) => renderer.generateDemoData(count, type),
      });
      renderer.start();
      return;
    }

    const producerOptions: Record<string, string> = {
      chartType,
      accentHex,
      showGrid: String(showGrid),
      demoCount: String(demoCount),
      zoom: String(zoom),
      panOffset: String(panOffset),
    };

    this.client = new NativeSurfaceClient(this.canvas, {
      surfaceId: this.surfaceId,
      producer: 'native-charts',
      alpha,
      fps: this.options.fps ?? 60,
      bitrate: this.options.bitrate ?? 12_000_000,
      width: this.options.width,
      height: this.options.height,
      useWorker: this.options.useWorker,
      forwardInput: this.options.forwardInput,
      autoResize: this.options.autoResize,
      options: producerOptions,
      onTelemetry: this.options.onTelemetry,
      onError: this.options.onError,
    });

    await this.client.start();
  }

  public async stop(): Promise<void> {
    if (!this.started) return;
    this.started = false;

    if (this.webRenderer) {
      unregisterWebChartsSurface(this.surfaceId);
      this.webRenderer.stop();
      this.webRenderer = null;
    }

    if (this.client) {
      await this.client.stop();
      this.client = null;
    }
  }

  public async setSeries(options: Omit<SetSeriesOptions, 'surfaceId'>): Promise<void> {
    await NativeCharts.setSeries({
      surfaceId: this.surfaceId,
      ...options,
    });
  }

  public async appendPoint(options: Omit<AppendPointOptions, 'surfaceId'>): Promise<void> {
    await NativeCharts.appendPoint({
      surfaceId: this.surfaceId,
      ...options,
    });
  }

  public async setViewport(options: Omit<SetViewportOptions, 'surfaceId'>): Promise<void> {
    await NativeCharts.setViewport({
      surfaceId: this.surfaceId,
      ...options,
    });
  }

  public async generateDemoData(
    options: Omit<GenerateDemoDataOptions, 'surfaceId'> = {},
  ): Promise<GenerateDemoDataResult> {
    return NativeCharts.generateDemoData({
      surfaceId: this.surfaceId,
      ...options,
    });
  }

  public async sendCommand(command: string, payload?: Record<string, string>): Promise<SendSurfaceCommandResult> {
    if (this.client) {
      return this.client.sendCommand(command, payload);
    }
    return { result: {} };
  }
}
