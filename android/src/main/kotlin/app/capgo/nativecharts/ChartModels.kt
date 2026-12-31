package app.capgo.nativecharts

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

enum class NativeChartType(val wireName: String) {
    LINE("line"),
    AREA("area"),
    CANDLESTICK("candlestick"),
    BAR("bar"),
    SPARKLINE("sparkline");

    companion object {
        fun parse(raw: String?): NativeChartType {
            val normalized = raw?.trim()?.lowercase(Locale.US) ?: return AREA
            return entries.firstOrNull { it.wireName == normalized } ?: AREA
        }
    }
}

data class NativeChartPoint(
    val value: Double,
    val timestamp: Long = 0L,
    val label: String? = null
)

data class NativeCandlePoint(
    val open: Double,
    val high: Double,
    val low: Double,
    val close: Double,
    val timestamp: Long = 0L,
    val volume: Double = 0.0
)

data class ChartViewport(
    val zoom: Double = 1.0,
    val panOffset: Double = 1.0,
    val scrubActive: Boolean = false,
    val scrubNormX: Double = 0.5,
    val scrubNormY: Double = 0.5
)

data class ChartRenderSnapshot(
    val chartType: NativeChartType,
    val points: List<NativeChartPoint>,
    val candles: List<NativeCandlePoint>,
    val accentColor: Int,
    val showGrid: Boolean,
    val viewport: ChartViewport,
    val revision: Long
)

data class ChartIndexWindow(
    val startIndex: Int,
    val endIndex: Int
) {
    val count: Int get() = (endIndex - startIndex).coerceAtLeast(0)
}

data class ChartValueBounds(
    val minValue: Double,
    val maxValue: Double
) {
    val range: Double get() = max(1e-6, maxValue - minValue)
}

object ChartDataGenerator {
    fun generate(requestedCount: Int): Pair<List<NativeChartPoint>, List<NativeCandlePoint>> {
        val safeCount = requestedCount.coerceIn(32, 100_000)
        val points = ArrayList<NativeChartPoint>(safeCount)
        val candles = ArrayList<NativeCandlePoint>(safeCount)

        val nowMs = System.currentTimeMillis()
        var price = 148.5
        var seed = 0x5F3759DFu

        fun nextUnit(): Double {
            seed = seed * 1_664_525u + 1_013_904_223u
            return seed.toDouble() / UInt.MAX_VALUE.toDouble()
        }

        for (idx in 0 until safeCount) {
            val progress = idx.toDouble() / safeCount.toDouble()
            val trend = sin(progress * PI * 6.0) * 0.14 + cos(progress * PI * 19.0) * 0.09
            val volatility = 0.45 + 0.55 * abs(sin(progress * PI * 11.0))
            val shock = (nextUnit() - 0.495) * 1.45 * volatility
            val openVal = price
            val closeVal = max(12.0, openVal + trend + shock)
            val wickUp = abs(nextUnit() * 0.85 * volatility)
            val wickDown = abs(nextUnit() * 0.85 * volatility)
            val highVal = max(openVal, closeVal) + wickUp
            val lowVal = max(8.0, min(openVal, closeVal) - wickDown)
            val ts = nowMs - (safeCount - idx) * 1000L
            val volume = 200.0 + nextUnit() * 1800.0

            points.add(NativeChartPoint(value = closeVal, timestamp = ts))
            candles.add(
                NativeCandlePoint(
                    open = openVal,
                    high = highVal,
                    low = lowVal,
                    close = closeVal,
                    timestamp = ts,
                    volume = volume
                )
            )
            price = closeVal
        }
        return points to candles
    }

    fun deriveCandles(points: List<NativeChartPoint>): List<NativeCandlePoint> {
        val output = ArrayList<NativeCandlePoint>(points.size)
        for (idx in points.indices) {
            val value = points[idx].value
            val openVal = if (idx > 0) points[idx - 1].value else value
            val spread = max(max(abs(value - openVal) * 0.35, abs(value) * 0.002), 0.05)
            output.add(
                NativeCandlePoint(
                    open = openVal,
                    high = max(openVal, value) + spread,
                    low = min(openVal, value) - spread,
                    close = value,
                    timestamp = points[idx].timestamp
                )
            )
        }
        return output
    }
}

object ChartDecimator {
    private const val MIN_VISIBLE_POINTS = 8

    val DEFAULT_ACCENT: Int = 0xFF22D3EE.toInt()
    val BULLISH_COLOR: Int = 0xFF10B981.toInt()
    val BEARISH_COLOR: Int = 0xFFF43F5E.toInt()

    fun parseHexColor(hex: String?): Int {
        if (hex.isNullOrBlank()) return DEFAULT_ACCENT
        val cleaned = hex.trim().removePrefix("#")
        return try {
            when (cleaned.length) {
                6 -> {
                    val rgb = cleaned.toInt(16)
                    (0xFF shl 24) or (rgb and 0x00FFFFFF)
                }
                3 -> {
                    val r = cleaned.substring(0, 1).toInt(16) * 17
                    val g = cleaned.substring(1, 2).toInt(16) * 17
                    val b = cleaned.substring(2, 3).toInt(16) * 17
                    (0xFF shl 24) or (r shl 16) or (g shl 8) or b
                }
                else -> DEFAULT_ACCENT
            }
        } catch (_: Throwable) {
            DEFAULT_ACCENT
        }
    }

    fun withAlpha(color: Int, alpha: Int): Int {
        return (alpha.coerceIn(0, 255) shl 24) or (color and 0x00FFFFFF)
    }

    fun visibleWindow(total: Int, zoom: Double, panOffset: Double): ChartIndexWindow {
        if (total <= 1) return ChartIndexWindow(0, total)
        val clampedZoom = zoom.coerceIn(1.0, 64.0)
        val clampedPan = panOffset.coerceIn(0.0, 1.0)
        val visibleCount = (total.toDouble() / clampedZoom).roundToInt().coerceIn(min(MIN_VISIBLE_POINTS, total), total)
        val maxStart = (total - visibleCount).coerceAtLeast(0)
        val startIdx = (maxStart.toDouble() * clampedPan).roundToInt()
        return ChartIndexWindow(startIdx, min(total, startIdx + visibleCount))
    }

    fun scalarBounds(points: List<NativeChartPoint>, window: ChartIndexWindow): ChartValueBounds {
        if (window.count <= 0) return ChartValueBounds(0.0, 1.0)
        var minVal = Double.POSITIVE_INFINITY
        var maxVal = Double.NEGATIVE_INFINITY
        for (idx in window.startIndex until window.endIndex) {
            val v = points[idx].value
            if (v < minVal) minVal = v
            if (v > maxVal) maxVal = v
        }
        return paddedBounds(minVal, maxVal)
    }

    fun candleBounds(candles: List<NativeCandlePoint>, window: ChartIndexWindow): ChartValueBounds {
        if (window.count <= 0) return ChartValueBounds(0.0, 1.0)
        var minVal = Double.POSITIVE_INFINITY
        var maxVal = Double.NEGATIVE_INFINITY
        for (idx in window.startIndex until window.endIndex) {
            val c = candles[idx]
            if (c.low < minVal) minVal = c.low
            if (c.high > maxVal) maxVal = c.high
        }
        return paddedBounds(minVal, maxVal)
    }

    private fun paddedBounds(rawMin: Double, rawMax: Double): ChartValueBounds {
        val span = rawMax - rawMin
        val pad = if (span > 1e-6) span * 0.08 else max(1.0, abs(rawMax) * 0.05)
        return ChartValueBounds(rawMin - pad, rawMax + pad)
    }

    fun formatAxisLabel(value: Double): String {
        val mag = abs(value)
        return when {
            mag >= 1_000_000.0 -> String.format(Locale.US, "%.2fM", value / 1_000_000.0)
            mag >= 10_000.0 -> String.format(Locale.US, "%.1fk", value / 1_000.0)
            mag >= 100.0 -> String.format(Locale.US, "%.1f", value)
            else -> String.format(Locale.US, "%.2f", value)
        }
    }
}
