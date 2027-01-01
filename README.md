# @capgo/capacitor-native-charts

<!-- native-surface-hero -->
<p align="center"><b>Charts with 10,000+ points that stay smooth. Line, area, candlestick, bar, and sparkline, rendered natively into an HTML <code>&lt;canvas&gt;</code>.</b></p>

<p align="center"><img src="https://raw.githubusercontent.com/Cap-go/capacitor-native-charts/main/assets/hero.png" alt="Native area chart with crosshair and price axis" width="720" /></p>
<p align="center"><sub>Browser preview over a striped page, to show the transparency. iOS and Android render it natively.</sub></p>

Trading, health, and IoT apps need large charts that update live, and JavaScript chart libraries slow down a phone WebView. **Native Charts draws the chart in native code**, reduces points to what the screen can show, and streams frames into a canvas element you style with CSS.

## Why it's special

- **It is just a `<canvas>`.** Rounded corners, `z-index`, CSS transforms, scrolling, and HTML modals on top all work, because the native frames land in a normal DOM element. No native view floating over your WebView, no transparent-WebView hacks.
- **Real transparency.** Set `alpha="true"` on the element (or `alpha: true` on `NativeChartsSurface`) and frames carry an alpha channel, so the chart floats over your own HTML, gradients, and photos.
- **Touch goes back to native.** Drag, tap, and pinch on the canvas are sent to the native renderer in real time.
- **Runs in the browser too.** The same API has a WebGL / Canvas2D preview, so you can build and test the UI on desktop before opening Xcode or Android Studio.
- **Five chart types:** line, area, candlestick (OHLC), bar, and sparkline.
- **Big data, smooth frames.** Min-max decimation keeps 10,000+ samples responsive.
- **Live ticks.** Append points with `appendPoint()` without resending the whole series.
- **Gestures included.** Crosshair scrubbing, pinch to zoom, and panning.

## Try it in 30 seconds

```bash
bun add @capgo/capacitor-native-charts
bunx cap sync
```

```ts
import { defineNativeChartsElement } from '@capgo/capacitor-native-charts';
defineNativeChartsElement();
```

```html
<native-charts-canvas chart-type="candlestick" demo-count="10000"></native-charts-canvas>
```

[Documentation](https://capgo.app/docs/plugins/native-charts/) · [All Native Surface libraries](https://capgo.app/libraries/) · [Demo app with every library](https://github.com/Cap-go/capacitor-native-surface/tree/main/example-app)

<p align="center"><sub>Part of the <b>Native Surface</b> family: <a href="https://github.com/Cap-go/capacitor-native-surface">surface</a> · <a href="https://github.com/Cap-go/capacitor-native-shader">shader</a> · <a href="https://github.com/Cap-go/capacitor-native-3d">3d</a> · <a href="https://github.com/Cap-go/capacitor-native-charts">charts</a> · <a href="https://github.com/Cap-go/capacitor-native-popup">popup</a> · <a href="https://github.com/Cap-go/capacitor-native-lottie">lottie</a> · <a href="https://capgo.app/libraries/">all libraries</a></sub></p>
<!-- /native-surface-hero -->

<a href="https://capgo.app/?ref=plugin_native_charts"><img src="https://capgo.app/readme-banner.svg?repo=Cap-go/capacitor-native-charts" alt="Capgo - Build Capacitor apps with AI, ship updates instantly" /></a>

<div align="center">
  <p><b>Capgo</b>: push fixes to your Capacitor users in minutes, build signed iOS and Android apps without a Mac, and roll back in one click.</p>
  <h2><a href="https://capgo.app/register/?ref=plugin_native_charts">➡️ Get started for free</a></h2>
  <p>14-day free trial</p>
</div>

> 🤖 **Building with an AI coding agent?** Install [Capgo skills](https://capgo.app/skills/?ref=plugin_native_charts) so Claude Code, Codex, Cursor, Copilot, or Gemini CLI know how to install and use `@capgo/capacitor-native-charts` in your Capacitor app: `npx skills add Cap-go/capgo-skills`. Then ask your agent: *"Add @capgo/capacitor-native-charts to my Capacitor app and wire it up."* [Agent setup guides](https://capgo.app/agents/?ref=plugin_native_charts) · [Hosted MCP](https://capgo.app/docs/ai/mcp/?ref=plugin_native_charts)

High-frequency **60–120 FPS native GPU charts** rendered directly inside a real DOM `<canvas>` for **Capacitor 9** on **iOS 16+**, **Android API 26+**, and **Web**. Powered by `@capgo/capacitor-native-surface` Mode A streaming with min-max decimation for 10,000+ samples, OHLC candlesticks, gradient area fills, pinch-to-zoom, crosshair scrubbing, stacked RGB+Alpha transparency, and live streaming ticks.

## Built and maintained with AI

We build, improve and fix our plugins with heavy use of AI, so issues usually get fixed in under a day and pull requests get feedback the same day. A human still reviews, tests and merges 50+ pull requests daily.

- Most plugin issues get a fix pull request the same day, often within a couple of hours, and are usually resolved in one to two days.
- Every pull request goes through our AI review system, usually within minutes.
- Our AI pre-checks tests, code review, conventions and security, then a human reviews, tests and merges.
- A human, Martin, reviews, tests and merges 50+ pull requests every day.
- In the last 90 days, 95% of plugin issues were resolved.

[Learn more about how we build with AI](https://capgo.app/docs/plugins/ai-engineering/)

## Features

- **5 Chart Types:** `line`, `area` (vertical gradient fill), `candlestick` (OHLC with bullish/bearish wicks), `bar`, and `sparkline`.
- **10,000+ Points at 60–120 FPS:** Native Accelerate/vDSP bounds scanning on iOS and min-max pixel-bucket decimation on iOS, Android, and Web.
- **Interactive Gestures:** Pointer crosshair scrub tooltip with sample index & value, plus pinch-to-zoom and horizontal viewport panning.
- **Live Streaming Ticks:** Append real-time scalar or OHLC quotes via `appendPoint()` without re-serializing the entire series.
- **True DOM `<canvas>` Compositing:** CSS `border-radius`, `z-index`, scrolling, HTML HUDs, and optional stacked RGB+Alpha transparency work natively.
- **Zero-Framework Custom Element & Web Fallback:** Drop in `<native-charts-canvas>` or `NativeChartsSurface` and get a matching 60 FPS Canvas2D fallback in desktop browsers.

## Compatibility

| Plugin version | Capacitor compatibility | Maintained |
| -------------- | ----------------------- | ---------- |
| v9.\*.\* | v9.\*.\* | ✅ |

## Install

```bash
bun add @capgo/capacitor-native-charts
bunx cap sync
```

Native Surface comes with it: with Swift Package Manager (the Capacitor 9 default) and on Android, `cap sync` adds its native code. Nothing else to install or configure.

- **CocoaPods apps** also run `bun add @capgo/capacitor-native-surface`, because Native Surface is not on the CocoaPods trunk and Capacitor only writes Podfile entries for packages the app lists.
- If your app lists `@capgo/capacitor-native-surface` itself, keep it at 9.1.0 or later (`cap sync` stops with a message otherwise).

## Quick Start

### Custom Element (`<native-charts-canvas>`)

```html
<native-charts-canvas
  id="chart"
  chart-type="candlestick"
  accent="#22d3ee"
  demo-count="10000"
  fps="60"
  style="width: 100%; height: 320px; border-radius: 16px;"
></native-charts-canvas>
```

```typescript
import { defineNativeChartsElement, NativeChartsCanvasElement } from '@capgo/capacitor-native-charts';

defineNativeChartsElement();

const chartEl = document.getElementById('chart') as NativeChartsCanvasElement;
await chartEl.generateDemoData({ count: 10_000, chartType: 'candlestick' });
await chartEl.appendPoint({ value: 152.4, open: 151.8, high: 152.9, low: 151.5, close: 152.4 });
```

### Programmatic API (`NativeChartsSurface`)

```typescript
import { NativeChartsSurface } from '@capgo/capacitor-native-charts';

const canvas = document.querySelector('canvas')!;
const chart = new NativeChartsSurface(canvas, {
  chartType: 'area',
  accentHex: '#22d3ee',
  showGrid: true,
  alpha: false,
  demoCount: 10_000,
  fps: 60,
  onTelemetry: (stats) => console.log(`${stats.fps} FPS (${stats.rendererMode})`),
});

await chart.start();
await chart.setViewport({ zoom: 4, panOffset: 1 });
await chart.appendPoint({ value: 154.12 });
```

## Platform Notes

- **iOS:** Registers the `native-charts` producer automatically in `NativeChartsPlugin.load()`. Uses `Accelerate` (`vDSP`), `CoreGraphics`, `CoreText`, and `CVPixelBufferPool` streamed via `CapgoNativeSurfaceCore` (VideoToolbox H.264 -> WebCodecs/WebGL2).
- **Android:** Registers the `native-charts` producer automatically in `NativeChartsPlugin.load()`. Renders directly onto the hardware `MediaCodec` `Surface` with optional stacked RGB+Alpha transparency.
- **Web:** Automatically falls back to a decimated Canvas2D renderer with identical chart types, crosshair scrubbing, wheel/pinch zoom, and live streaming ticks.

## Example App

The `example-app/` folder contains a live trading and telemetry dashboard with 10,000-point native generation, chart type switcher, live tick stream simulator, zoom/pan controls, transparency toggle, and FPS HUD.

## API

<docgen-index>

* [`getPluginVersion()`](#getpluginversion)
* [`setSeries(...)`](#setseries)
* [`appendPoint(...)`](#appendpoint)
* [`setViewport(...)`](#setviewport)
* [`generateDemoData(...)`](#generatedemodata)
* [Interfaces](#interfaces)
* [Type Aliases](#type-aliases)

</docgen-index>

<docgen-api>
<!--Update the source file JSDoc comments and rerun docgen to update the docs below-->

Capacitor plugin interface for `@capgo/capacitor-native-charts`.

Streams 60–120 FPS native GPU-accelerated financial and telemetry charts into a DOM `<canvas>`
via `@capgo/capacitor-native-surface`, with min-max decimation for 10,000+ points, pinch-to-zoom,
crosshair scrubbing, stacked alpha transparency, and live streaming ticks.

### getPluginVersion()

```typescript
getPluginVersion() => Promise<PluginVersionResult>
```

Returns the plugin version string (`"9.0.0"`).

**Returns:** <code>Promise&lt;<a href="#pluginversionresult">PluginVersionResult</a>&gt;</code>

--------------------


### setSeries(...)

```typescript
setSeries(options: SetSeriesOptions) => Promise<void>
```

Replaces the active dataset, chart type, accent color, and grid visibility for a chart surface.

| Param         | Type                                                          |
| ------------- | ------------------------------------------------------------- |
| **`options`** | <code><a href="#setseriesoptions">SetSeriesOptions</a></code> |

--------------------


### appendPoint(...)

```typescript
appendPoint(options: AppendPointOptions) => Promise<void>
```

Appends a single live streaming tick (scalar value and/or OHLC candle) to a chart surface.

| Param         | Type                                                              |
| ------------- | ----------------------------------------------------------------- |
| **`options`** | <code><a href="#appendpointoptions">AppendPointOptions</a></code> |

--------------------


### setViewport(...)

```typescript
setViewport(options: SetViewportOptions) => Promise<void>
```

Updates the horizontal zoom factor and pan offset for a chart surface.

| Param         | Type                                                              |
| ------------- | ----------------------------------------------------------------- |
| **`options`** | <code><a href="#setviewportoptions">SetViewportOptions</a></code> |

--------------------


### generateDemoData(...)

```typescript
generateDemoData(options: GenerateDemoDataOptions) => Promise<GenerateDemoDataResult>
```

Generates a high-density synthetic market/telemetry dataset natively without JS bridge serialization overhead.

| Param         | Type                                                                        |
| ------------- | --------------------------------------------------------------------------- |
| **`options`** | <code><a href="#generatedemodataoptions">GenerateDemoDataOptions</a></code> |

**Returns:** <code>Promise&lt;<a href="#generatedemodataresult">GenerateDemoDataResult</a>&gt;</code>

--------------------


### Interfaces


#### PluginVersionResult

Plugin version response payload.

| Prop          | Type                | Description                                       |
| ------------- | ------------------- | ------------------------------------------------- |
| **`version`** | <code>string</code> | Plugin implementation version string (`"9.0.0"`). |


#### SetSeriesOptions

Options for replacing the dataset and visual style of a chart surface.

| Prop            | Type                                            | Description                                                                  | Default                |
| --------------- | ----------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------- |
| **`surfaceId`** | <code>string</code>                             | Target active chart surface identifier.                                      |                        |
| **`chartType`** | <code><a href="#charttype">ChartType</a></code> | Chart visualization mode.                                                    |                        |
| **`points`**    | <code>ChartPoint[]</code>                       | Scalar data points used by `line`, `area`, `bar`, and `sparkline` charts.    |                        |
| **`candles`**   | <code>CandlePoint[]</code>                      | Optional OHLC candlestick bars used when `chartType` is `'candlestick'`.     |                        |
| **`accentHex`** | <code>string</code>                             | Primary series accent color in hex format (e.g. `'#22d3ee'` or `'#38bdf8'`). | <code>'#22d3ee'</code> |
| **`showGrid`**  | <code>boolean</code>                            | Whether to render background horizontal/vertical gridlines and Y-axis ticks. | <code>true</code>      |


#### ChartPoint

Single scalar sample in a time-series chart (`line`, `area`, `bar`, `sparkline`).

| Prop            | Type                | Description                              |
| --------------- | ------------------- | ---------------------------------------- |
| **`value`**     | <code>number</code> | Numeric Y-axis sample value.             |
| **`timestamp`** | <code>number</code> | Optional Unix timestamp in milliseconds. |
| **`label`**     | <code>string</code> | Optional short label shown in tooltips.  |


#### CandlePoint

Single OHLC candlestick interval for `'candlestick'` charts.

| Prop            | Type                | Description                                         |
| --------------- | ------------------- | --------------------------------------------------- |
| **`open`**      | <code>number</code> | Opening price or value for the interval.            |
| **`high`**      | <code>number</code> | Highest price or value reached during the interval. |
| **`low`**       | <code>number</code> | Lowest price or value reached during the interval.  |
| **`close`**     | <code>number</code> | Closing price or value for the interval.            |
| **`timestamp`** | <code>number</code> | Optional Unix timestamp in milliseconds.            |
| **`volume`**    | <code>number</code> | Optional interval volume.                           |


#### AppendPointOptions

Options for appending a single live streaming tick to a chart surface.

| Prop            | Type                | Description                                                         |
| --------------- | ------------------- | ------------------------------------------------------------------- |
| **`surfaceId`** | <code>string</code> | Target active chart surface identifier.                             |
| **`value`**     | <code>number</code> | Numeric value of the incoming live tick.                            |
| **`timestamp`** | <code>number</code> | Optional Unix timestamp in milliseconds (defaults to current time). |
| **`open`**      | <code>number</code> | Optional OHLC opening value for candlestick streams.                |
| **`high`**      | <code>number</code> | Optional OHLC high value for candlestick streams.                   |
| **`low`**       | <code>number</code> | Optional OHLC low value for candlestick streams.                    |
| **`close`**     | <code>number</code> | Optional OHLC close value for candlestick streams.                  |


#### SetViewportOptions

Options for controlling zoom magnification and horizontal pan viewport offset.

| Prop            | Type                | Description                                                                          |
| --------------- | ------------------- | ------------------------------------------------------------------------------------ |
| **`zoom`**      | <code>number</code> | Horizontal zoom factor (`1.0` shows the full series, higher values zoom in).         |
| **`panOffset`** | <code>number</code> | Normalized horizontal pan offset in `[0, 1]` where `1` aligns to the latest samples. |
| **`surfaceId`** | <code>string</code> | Target active chart surface identifier.                                              |


#### GenerateDemoDataResult

Result returned by `generateDemoData()`.

| Prop        | Type                | Description                                                          |
| ----------- | ------------------- | -------------------------------------------------------------------- |
| **`count`** | <code>number</code> | Total number of samples generated and loaded into the chart surface. |


#### GenerateDemoDataOptions

Options for generating high-density synthetic market/telemetry data directly in native code.

| Prop            | Type                                            | Description                                                                     | Default            |
| --------------- | ----------------------------------------------- | ------------------------------------------------------------------------------- | ------------------ |
| **`surfaceId`** | <code>string</code>                             | Target active chart surface identifier.                                         |                    |
| **`count`**     | <code>number</code>                             | Number of data points to generate natively (clamped between `32` and `100000`). | <code>10000</code> |
| **`chartType`** | <code><a href="#charttype">ChartType</a></code> | Optional chart type to switch to after generating the dataset.                  |                    |


### Type Aliases


#### ChartType

Supported high-frequency native chart visualization styles.

<code>'line' | 'area' | 'candlestick' | 'bar' | 'sparkline'</code>

</docgen-api>
