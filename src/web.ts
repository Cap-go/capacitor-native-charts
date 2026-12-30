import { WebPlugin } from '@capacitor/core';

import type {
  AppendPointOptions,
  GenerateDemoDataOptions,
  GenerateDemoDataResult,
  NativeChartsPlugin,
  PluginVersionResult,
  SetSeriesOptions,
  SetViewportOptions,
} from './definitions';
import { buildDemoChartData, getWebChartsSurface, upsertPendingChartState } from './web-registry';

export class NativeChartsWeb extends WebPlugin implements NativeChartsPlugin {
  async getPluginVersion(): Promise<PluginVersionResult> {
    return {
      version: '9.0.0',
    };
  }

  async setSeries(options: SetSeriesOptions): Promise<void> {
    const controller = getWebChartsSurface(options.surfaceId);
    if (controller) {
      controller.applySetSeries({
        chartType: options.chartType,
        points: options.points,
        candles: options.candles,
        accentHex: options.accentHex,
        showGrid: options.showGrid,
      });
      return;
    }
    upsertPendingChartState(options.surfaceId, {
      chartType: options.chartType,
      points: options.points,
      candles: options.candles,
      accentHex: options.accentHex,
      showGrid: options.showGrid,
    });
  }

  async appendPoint(options: AppendPointOptions): Promise<void> {
    const controller = getWebChartsSurface(options.surfaceId);
    if (controller) {
      controller.applyAppendPoint({
        value: options.value,
        timestamp: options.timestamp,
        open: options.open,
        high: options.high,
        low: options.low,
        close: options.close,
      });
    }
  }

  async setViewport(options: SetViewportOptions): Promise<void> {
    const controller = getWebChartsSurface(options.surfaceId);
    if (controller) {
      controller.applySetViewport({
        zoom: options.zoom,
        panOffset: options.panOffset,
      });
      return;
    }
    upsertPendingChartState(options.surfaceId, {
      zoom: options.zoom,
      panOffset: options.panOffset,
    });
  }

  async generateDemoData(options: GenerateDemoDataOptions): Promise<GenerateDemoDataResult> {
    const requested = options.count ?? 10_000;
    const controller = getWebChartsSurface(options.surfaceId);
    if (controller) {
      const count = controller.applyGenerateDemoData(requested, options.chartType);
      return { count };
    }
    const demo = buildDemoChartData(requested);
    upsertPendingChartState(options.surfaceId, {
      chartType: options.chartType ?? 'area',
      points: demo.points,
      candles: demo.candles,
    });
    return { count: demo.points.length };
  }
}
