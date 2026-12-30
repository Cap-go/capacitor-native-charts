import Foundation

@objc public class NativeCharts: NSObject {
    public static let pluginVersion = "9.0.0"

    @objc public func getPluginVersion() -> String {
        return Self.pluginVersion
    }

    public func setSeries(
        surfaceId: String,
        chartType: NativeChartType,
        points: [NativeChartPoint],
        candles: [NativeCandlePoint]?,
        accentHex: String?,
        showGrid: Bool?
    ) {
        NativeChartsStore.shared.setSeries(
            surfaceId: surfaceId,
            chartType: chartType,
            points: points,
            candles: candles,
            accentHex: accentHex,
            showGrid: showGrid
        )
    }

    public func appendPoint(
        surfaceId: String,
        value: Double,
        timestamp: Double?,
        open: Double?,
        high: Double?,
        low: Double?,
        close: Double?
    ) {
        NativeChartsStore.shared.appendPoint(
            surfaceId: surfaceId,
            value: value,
            timestamp: timestamp,
            open: open,
            high: high,
            low: low,
            close: close
        )
    }

    public func setViewport(surfaceId: String, zoom: Double?, panOffset: Double?) {
        NativeChartsStore.shared.setViewport(surfaceId: surfaceId, zoom: zoom, panOffset: panOffset)
    }

    public func generateDemoData(surfaceId: String, count: Int, chartType: NativeChartType?) -> Int {
        return NativeChartsStore.shared.generateDemoData(
            surfaceId: surfaceId,
            count: count,
            chartType: chartType
        )
    }
}
