package app.capgo.nativecharts

import app.capgo.nativesurface.core.NativeSurfaceRegistry
import app.capgo.nativesurface.plugin.CapacitorNativeSurfacePlugin
import com.getcapacitor.JSArray
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin

@CapacitorPlugin(name = "NativeCharts")
class NativeChartsPlugin : Plugin() {
    private val implementation = NativeCharts()

    override fun load() {
        super.load()
        // Apps never install Native Surface: register its bridge when the app does not list it.
        CapacitorNativeSurfacePlugin.ensureRegistered(bridge)
        NativeSurfaceRegistry.registerProducer("native-charts") {
            NativeChartsProducer()
        }
    }

    @PluginMethod
    fun getPluginVersion(call: PluginCall) {
        call.resolve(JSObject().apply { put("version", implementation.getPluginVersion()) })
    }

    @PluginMethod
    fun setSeries(call: PluginCall) {
        val surfaceId = call.getString("surfaceId")
        if (surfaceId.isNullOrEmpty()) {
            call.reject("surfaceId is required")
            return
        }
        val chartType = NativeChartType.parse(call.getString("chartType"))
        val accentHex = call.getString("accentHex")
        val showGrid = call.getBoolean("showGrid")
        val points = parsePoints(call.getArray("points"))
        val candles = call.getArray("candles")?.let { parseCandles(it) }

        implementation.setSeries(surfaceId, chartType, points, candles, accentHex, showGrid)
        call.resolve()
    }

    @PluginMethod
    fun appendPoint(call: PluginCall) {
        val surfaceId = call.getString("surfaceId")
        if (surfaceId.isNullOrEmpty()) {
            call.reject("surfaceId is required")
            return
        }
        val value = call.getDouble("value")
        if (value == null) {
            call.reject("value is required")
            return
        }
        val timestamp = call.getDouble("timestamp")?.toLong()
        implementation.appendPoint(
            surfaceId = surfaceId,
            value = value,
            timestamp = timestamp,
            open = call.getDouble("open"),
            high = call.getDouble("high"),
            low = call.getDouble("low"),
            close = call.getDouble("close")
        )
        call.resolve()
    }

    @PluginMethod
    fun setViewport(call: PluginCall) {
        val surfaceId = call.getString("surfaceId")
        if (surfaceId.isNullOrEmpty()) {
            call.reject("surfaceId is required")
            return
        }
        implementation.setViewport(
            surfaceId = surfaceId,
            zoom = call.getDouble("zoom"),
            panOffset = call.getDouble("panOffset")
        )
        call.resolve()
    }

    @PluginMethod
    fun generateDemoData(call: PluginCall) {
        val surfaceId = call.getString("surfaceId")
        if (surfaceId.isNullOrEmpty()) {
            call.reject("surfaceId is required")
            return
        }
        val count = call.getInt("count") ?: 10_000
        val chartType = call.getString("chartType")?.let { NativeChartType.parse(it) }
        val total = implementation.generateDemoData(surfaceId, count, chartType)
        call.resolve(JSObject().apply { put("count", total) })
    }

    private fun parsePoints(array: JSArray?): List<NativeChartPoint> {
        if (array == null) return emptyList()
        val output = ArrayList<NativeChartPoint>(array.length())
        for (idx in 0 until array.length()) {
            val obj = array.optJSONObject(idx) ?: continue
            val value = when {
                obj.has("value") -> obj.optDouble("value", Double.NaN)
                obj.has("y") -> obj.optDouble("y", Double.NaN)
                else -> Double.NaN
            }
            if (!value.isFinite()) continue
            val timestamp = obj.optLong("timestamp", 0L)
            val label = if (obj.has("label") && !obj.isNull("label")) obj.optString("label") else null
            output.add(NativeChartPoint(value = value, timestamp = timestamp, label = label))
        }
        return output
    }

    private fun parseCandles(array: JSArray): List<NativeCandlePoint> {
        val output = ArrayList<NativeCandlePoint>(array.length())
        for (idx in 0 until array.length()) {
            val obj = array.optJSONObject(idx) ?: continue
            val open = obj.optDouble("open", Double.NaN)
            val high = obj.optDouble("high", Double.NaN)
            val low = obj.optDouble("low", Double.NaN)
            val close = obj.optDouble("close", Double.NaN)
            if (!open.isFinite() || !high.isFinite() || !low.isFinite() || !close.isFinite()) continue
            val timestamp = obj.optLong("timestamp", 0L)
            val volume = obj.optDouble("volume", 0.0)
            output.add(
                NativeCandlePoint(
                    open = open,
                    high = high,
                    low = low,
                    close = close,
                    timestamp = timestamp,
                    volume = volume
                )
            )
        }
        return output
    }
}
