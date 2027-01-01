package app.capgo.nativecharts

class NativeCharts {
    companion object {
        const val PLUGIN_VERSION = "9.0.3"
    }

    fun getPluginVersion(): String {
        return PLUGIN_VERSION
    }

    fun setSeries(
        surfaceId: String,
        chartType: NativeChartType,
        points: List<NativeChartPoint>,
        candles: List<NativeCandlePoint>?,
        accentHex: String?,
        showGrid: Boolean?
    ) {
        NativeChartsStore.setSeries(surfaceId, chartType, points, candles, accentHex, showGrid)
    }

    fun appendPoint(
        surfaceId: String,
        value: Double,
        timestamp: Long?,
        open: Double?,
        high: Double?,
        low: Double?,
        close: Double?
    ) {
        NativeChartsStore.appendPoint(surfaceId, value, timestamp, open, high, low, close)
    }

    fun setViewport(surfaceId: String, zoom: Double?, panOffset: Double?) {
        NativeChartsStore.setViewport(surfaceId, zoom, panOffset)
    }

    fun generateDemoData(surfaceId: String, count: Int, chartType: NativeChartType?): Int {
        return NativeChartsStore.generateDemoData(surfaceId, count, chartType)
    }
}
