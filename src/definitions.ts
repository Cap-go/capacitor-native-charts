/**
 * Supported high-frequency native chart visualization styles.
 */
export type ChartType = 'line' | 'area' | 'candlestick' | 'bar' | 'sparkline';

/**
 * Single scalar sample in a time-series chart (`line`, `area`, `bar`, `sparkline`).
 */
export interface ChartPoint {
  /**
   * Numeric Y-axis sample value.
   */
  value: number;
  /**
   * Optional Unix timestamp in milliseconds.
   */
  timestamp?: number;
  /**
   * Optional short label shown in tooltips.
   */
  label?: string;
}

/**
 * Single OHLC candlestick interval for `'candlestick'` charts.
 */
export interface CandlePoint {
  /**
   * Opening price or value for the interval.
   */
  open: number;
  /**
   * Highest price or value reached during the interval.
   */
  high: number;
  /**
   * Lowest price or value reached during the interval.
   */
  low: number;
  /**
   * Closing price or value for the interval.
   */
  close: number;
  /**
   * Optional Unix timestamp in milliseconds.
   */
  timestamp?: number;
  /**
   * Optional interval volume.
   */
  volume?: number;
}

/**
 * Plugin version response payload.
 */
export interface PluginVersionResult {
  /**
   * Plugin implementation version string (`"9.0.0"`).
   */
  version: string;
}

/**
 * Options for replacing the dataset and visual style of a chart surface.
 */
export interface SetSeriesOptions {
  /**
   * Target active chart surface identifier.
   */
  surfaceId: string;
  /**
   * Chart visualization mode.
   */
  chartType: ChartType;
  /**
   * Scalar data points used by `line`, `area`, `bar`, and `sparkline` charts.
   */
  points: ChartPoint[];
  /**
   * Optional OHLC candlestick bars used when `chartType` is `'candlestick'`.
   */
  candles?: CandlePoint[];
  /**
   * Primary series accent color in hex format (e.g. `'#22d3ee'` or `'#38bdf8'`).
   *
   * @default '#22d3ee'
   */
  accentHex?: string;
  /**
   * Whether to render background horizontal/vertical gridlines and Y-axis ticks.
   *
   * @default true
   */
  showGrid?: boolean;
}

/**
 * Options for appending a single live streaming tick to a chart surface.
 */
export interface AppendPointOptions {
  /**
   * Target active chart surface identifier.
   */
  surfaceId: string;
  /**
   * Numeric value of the incoming live tick.
   */
  value: number;
  /**
   * Optional Unix timestamp in milliseconds (defaults to current time).
   */
  timestamp?: number;
  /**
   * Optional OHLC opening value for candlestick streams.
   */
  open?: number;
  /**
   * Optional OHLC high value for candlestick streams.
   */
  high?: number;
  /**
   * Optional OHLC low value for candlestick streams.
   */
  low?: number;
  /**
   * Optional OHLC close value for candlestick streams.
   */
  close?: number;
}

/**
 * Options for controlling zoom magnification and horizontal pan viewport offset.
 */
export interface SetViewportOptions {
  /**
   * Horizontal zoom factor (`1.0` shows the full series, higher values zoom in).
   */
  zoom?: number;
  /**
   * Normalized horizontal pan offset in `[0, 1]` where `1` aligns to the latest samples.
   */
  panOffset?: number;
  /**
   * Target active chart surface identifier.
   */
  surfaceId: string;
}

/**
 * Options for generating high-density synthetic market/telemetry data directly in native code.
 */
export interface GenerateDemoDataOptions {
  /**
   * Target active chart surface identifier.
   */
  surfaceId: string;
  /**
   * Number of data points to generate natively (clamped between `32` and `100000`).
   *
   * @default 10000
   */
  count?: number;
  /**
   * Optional chart type to switch to after generating the dataset.
   */
  chartType?: ChartType;
}

/**
 * Result returned by `generateDemoData()`.
 */
export interface GenerateDemoDataResult {
  /**
   * Total number of samples generated and loaded into the chart surface.
   */
  count: number;
}

/**
 * Capacitor plugin interface for `@capgo/capacitor-native-charts`.
 *
 * Streams 60–120 FPS native GPU-accelerated financial and telemetry charts into a DOM `<canvas>`
 * via `@capgo/capacitor-native-surface`, with min-max decimation for 10,000+ points, pinch-to-zoom,
 * crosshair scrubbing, stacked alpha transparency, and live streaming ticks.
 */
export interface NativeChartsPlugin {
  /**
   * Returns the plugin version string (`"9.0.0"`).
   */
  getPluginVersion(): Promise<PluginVersionResult>;

  /**
   * Replaces the active dataset, chart type, accent color, and grid visibility for a chart surface.
   */
  setSeries(options: SetSeriesOptions): Promise<void>;

  /**
   * Appends a single live streaming tick (scalar value and/or OHLC candle) to a chart surface.
   */
  appendPoint(options: AppendPointOptions): Promise<void>;

  /**
   * Updates the horizontal zoom factor and pan offset for a chart surface.
   */
  setViewport(options: SetViewportOptions): Promise<void>;

  /**
   * Generates a high-density synthetic market/telemetry dataset natively without JS bridge serialization overhead.
   */
  generateDemoData(options: GenerateDemoDataOptions): Promise<GenerateDemoDataResult>;
}
