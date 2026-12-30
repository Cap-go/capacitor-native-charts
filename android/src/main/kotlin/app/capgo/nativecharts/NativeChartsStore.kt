package app.capgo.nativecharts

import java.util.concurrent.ConcurrentHashMap
import kotlin.math.max
import kotlin.math.min

fun interface NativeChartsDirtyListener {
    fun onChartDirty()
}

private class ChartSurfaceRecord {
    var chartType: NativeChartType = NativeChartType.AREA
    val points: MutableList<NativeChartPoint> = ArrayList()
    val candles: MutableList<NativeCandlePoint> = ArrayList()
    var accentColor: Int = ChartDecimator.DEFAULT_ACCENT
    var showGrid: Boolean = true
    var viewport: ChartViewport = ChartViewport()
    var revision: Long = 1L
    var listener: NativeChartsDirtyListener? = null

    init {
        val (pts, cnd) = ChartDataGenerator.generate(2_000)
        points.addAll(pts)
        candles.addAll(cnd)
    }
}

object NativeChartsStore {
    private const val MAX_SAMPLES = 100_000
    private val records = ConcurrentHashMap<String, ChartSurfaceRecord>()

    private fun recordFor(surfaceId: String): ChartSurfaceRecord {
        return records.computeIfAbsent(surfaceId) { ChartSurfaceRecord() }
    }

    fun attach(
        surfaceId: String,
        listener: NativeChartsDirtyListener,
        options: Map<String, String>
    ) {
        val record = recordFor(surfaceId)
        synchronized(record) {
            record.listener = listener
            options["chartType"]?.let { record.chartType = NativeChartType.parse(it) }
            options["accentHex"]?.let { record.accentColor = ChartDecimator.parseHexColor(it) }
            options["showGrid"]?.let { record.showGrid = it != "false" && it != "0" }
            val zoomVal = options["zoom"]?.toDoubleOrNull()?.coerceIn(1.0, 64.0) ?: record.viewport.zoom
            val panVal = options["panOffset"]?.toDoubleOrNull()?.coerceIn(0.0, 1.0) ?: record.viewport.panOffset
            record.viewport = record.viewport.copy(zoom = zoomVal, panOffset = panVal)

            val demoCount = options["demoCount"]?.toIntOrNull()
            if (demoCount != null && record.revision == 1L) {
                val (pts, cnd) = ChartDataGenerator.generate(demoCount)
                record.points.clear()
                record.points.addAll(pts)
                record.candles.clear()
                record.candles.addAll(cnd)
            }
            record.revision += 1L
        }
        listener.onChartDirty()
    }

    fun detach(surfaceId: String, listener: NativeChartsDirtyListener) {
        val record = records[surfaceId] ?: return
        synchronized(record) {
            if (record.listener === listener) {
                record.listener = null
            }
        }
    }

    fun setSeries(
        surfaceId: String,
        chartType: NativeChartType,
        points: List<NativeChartPoint>,
        candles: List<NativeCandlePoint>?,
        accentHex: String?,
        showGrid: Boolean?
    ) {
        val listener = mutate(surfaceId) { record ->
            record.chartType = chartType
            record.points.clear()
            record.points.addAll(points)
            record.candles.clear()
            if (!candles.isNullOrEmpty()) {
                record.candles.addAll(candles)
            } else {
                record.candles.addAll(ChartDataGenerator.deriveCandles(points))
            }
            if (accentHex != null) {
                record.accentColor = ChartDecimator.parseHexColor(accentHex)
            }
            if (showGrid != null) {
                record.showGrid = showGrid
            }
        }
        listener?.onChartDirty()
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
        val listener = mutate(surfaceId) { record ->
            val ts = timestamp ?: System.currentTimeMillis()
            val prev = record.points.lastOrNull()?.value ?: value
            val openVal = open ?: prev
            val closeVal = close ?: value
            val highVal = high ?: max(openVal, closeVal)
            val lowVal = low ?: min(openVal, closeVal)

            record.points.add(NativeChartPoint(value = value, timestamp = ts))
            record.candles.add(
                NativeCandlePoint(
                    open = openVal,
                    high = highVal,
                    low = lowVal,
                    close = closeVal,
                    timestamp = ts
                )
            )
            if (record.points.size > MAX_SAMPLES) {
                record.points.subList(0, record.points.size - MAX_SAMPLES).clear()
            }
            if (record.candles.size > MAX_SAMPLES) {
                record.candles.subList(0, record.candles.size - MAX_SAMPLES).clear()
            }
        }
        listener?.onChartDirty()
    }

    fun setViewport(surfaceId: String, zoom: Double?, panOffset: Double?) {
        val listener = mutate(surfaceId) { record ->
            val nextZoom = if (zoom != null && zoom.isFinite()) zoom.coerceIn(1.0, 64.0) else record.viewport.zoom
            val nextPan = if (panOffset != null && panOffset.isFinite()) panOffset.coerceIn(0.0, 1.0) else record.viewport.panOffset
            record.viewport = record.viewport.copy(zoom = nextZoom, panOffset = nextPan)
        }
        listener?.onChartDirty()
    }

    fun setChartType(surfaceId: String, chartType: NativeChartType) {
        val listener = mutate(surfaceId) { record ->
            record.chartType = chartType
        }
        listener?.onChartDirty()
    }

    fun setAppearance(surfaceId: String, accentHex: String?, showGrid: Boolean?) {
        val listener = mutate(surfaceId) { record ->
            if (accentHex != null) {
                record.accentColor = ChartDecimator.parseHexColor(accentHex)
            }
            if (showGrid != null) {
                record.showGrid = showGrid
            }
        }
        listener?.onChartDirty()
    }

    fun generateDemoData(surfaceId: String, count: Int, chartType: NativeChartType?): Int {
        val (pts, cnd) = ChartDataGenerator.generate(count)
        val listener = mutate(surfaceId) { record ->
            record.points.clear()
            record.points.addAll(pts)
            record.candles.clear()
            record.candles.addAll(cnd)
            if (chartType != null) {
                record.chartType = chartType
            }
            record.viewport = record.viewport.copy(zoom = 1.0, panOffset = 1.0)
        }
        listener?.onChartDirty()
        return pts.size
    }

    fun updateScrub(surfaceId: String, active: Boolean, normX: Double, normY: Double) {
        val listener = mutate(surfaceId) { record ->
            record.viewport = record.viewport.copy(
                scrubActive = active,
                scrubNormX = normX.coerceIn(0.0, 1.0),
                scrubNormY = normY.coerceIn(0.0, 1.0)
            )
        }
        listener?.onChartDirty()
    }

    fun applyPinch(surfaceId: String, baseZoom: Double, scale: Double) {
        val listener = mutate(surfaceId) { record ->
            record.viewport = record.viewport.copy(
                zoom = (baseZoom * scale).coerceIn(1.0, 64.0),
                scrubActive = false
            )
        }
        listener?.onChartDirty()
    }

    fun currentZoom(surfaceId: String): Double {
        val record = records[surfaceId] ?: return 1.0
        synchronized(record) {
            return record.viewport.zoom
        }
    }

    fun snapshot(surfaceId: String): ChartRenderSnapshot {
        val record = recordFor(surfaceId)
        synchronized(record) {
            return ChartRenderSnapshot(
                chartType = record.chartType,
                points = ArrayList(record.points),
                candles = ArrayList(record.candles),
                accentColor = record.accentColor,
                showGrid = record.showGrid,
                viewport = record.viewport,
                revision = record.revision
            )
        }
    }

    private fun mutate(
        surfaceId: String,
        body: (ChartSurfaceRecord) -> Unit
    ): NativeChartsDirtyListener? {
        val record = recordFor(surfaceId)
        synchronized(record) {
            body(record)
            record.revision += 1L
            return record.listener
        }
    }
}
