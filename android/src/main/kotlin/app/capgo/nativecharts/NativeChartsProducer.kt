package app.capgo.nativecharts

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.Rect
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.os.SystemClock
import android.view.Surface
import app.capgo.nativesurface.core.NativeSurfaceConfig
import app.capgo.nativesurface.core.NativeSurfaceProducer
import app.capgo.nativesurface.core.SurfaceInputEvent
import app.capgo.nativesurface.core.SurfaceWire
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Hardware-accelerated Mode A `NativeSurfaceProducer` (`native-charts`) rendering
 * 60–120 FPS decimated financial and telemetry charts directly onto Android's MediaCodec Surface,
 * with stacked RGB+Alpha transparency, crosshair scrubbing, and pinch-to-zoom.
 */
class NativeChartsProducer : NativeSurfaceProducer, NativeChartsDirtyListener {
    override val producerType: String = "native-charts"

    private val running = AtomicBoolean(false)
    private val dirty = AtomicBoolean(true)
    private var renderThread: Thread? = null

    @Volatile private var activeSurfaceId: String = ""
    @Volatile private var pinchBaseZoom: Double? = null

    private val alphaExtractPaint = Paint().apply {
        colorFilter = ColorMatrixColorFilter(
            ColorMatrix(
                floatArrayOf(
                    0f, 0f, 0f, 1f, 0f,
                    0f, 0f, 0f, 1f, 0f,
                    0f, 0f, 0f, 1f, 0f,
                    0f, 0f, 0f, 0f, 255f
                )
            )
        )
    }

    override fun onChartDirty() {
        dirty.set(true)
    }

    override fun start(config: NativeSurfaceConfig, inputSurface: Surface, onFrameSubmitted: () -> Unit) {
        stop()
        activeSurfaceId = config.surfaceId
        running.set(true)
        dirty.set(true)
        NativeChartsStore.attach(config.surfaceId, this, config.options)

        val frameIntervalNs = 1_000_000_000L / config.fps.coerceIn(1, 120)

        renderThread = Thread({
            var offscreenBitmap: Bitmap? = null
            var offscreenCanvas: Canvas? = null
            var lastPushMs = 0L
            var deadline = System.nanoTime()

            try {
                while (running.get() && inputSurface.isValid) {
                    val remaining = deadline - System.nanoTime()
                    if (remaining > 0) {
                        try {
                            Thread.sleep(remaining / 1_000_000L, (remaining % 1_000_000L).toInt())
                        } catch (_: InterruptedException) {
                            break
                        }
                    }
                    if (!running.get()) break

                    val frameStart = System.nanoTime()
                    deadline += frameIntervalNs
                    if (deadline <= frameStart) {
                        deadline = frameStart + frameIntervalNs
                    }

                    val nowMs = SystemClock.elapsedRealtime()
                    val needsHeartbeat = nowMs - lastPushMs >= 750L
                    if (!dirty.getAndSet(false) && !needsHeartbeat) {
                        continue
                    }

                    val width = config.alignedWidth
                    val height = config.alignedHeight
                    val snapshot = NativeChartsStore.snapshot(config.surfaceId)

                    val surfaceCanvas = lockTargetCanvas(inputSurface) ?: break
                    try {
                        if (config.stackedAlpha) {
                            if (offscreenBitmap == null || offscreenBitmap.width != width || offscreenBitmap.height != height) {
                                offscreenBitmap?.recycle()
                                offscreenBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                                offscreenCanvas = Canvas(offscreenBitmap!!)
                            }
                            val bmp = offscreenBitmap!!
                            val bmpCanvas = offscreenCanvas!!
                            bmpCanvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
                            drawChart(bmpCanvas, snapshot, width, height, stackedAlpha = true)

                            surfaceCanvas.drawColor(Color.BLACK)
                            surfaceCanvas.drawBitmap(bmp, 0f, 0f, null)
                            val src = Rect(0, 0, width, height)
                            val dst = Rect(0, height, width, height * 2)
                            surfaceCanvas.drawBitmap(bmp, src, dst, alphaExtractPaint)
                        } else {
                            drawChart(surfaceCanvas, snapshot, width, height, stackedAlpha = false)
                        }
                    } finally {
                        try {
                            inputSurface.unlockCanvasAndPost(surfaceCanvas)
                            lastPushMs = nowMs
                            onFrameSubmitted()
                        } catch (_: Throwable) {
                            // Surface released during teardown
                        }
                    }
                }
            } finally {
                offscreenBitmap?.recycle()
            }
        }, "CapgoNativeCharts-Render").apply {
            isDaemon = true
            start()
        }
    }

    override fun stop() {
        running.set(false)
        val surfaceId = activeSurfaceId
        if (surfaceId.isNotEmpty()) {
            NativeChartsStore.detach(surfaceId, this)
        }
        try {
            renderThread?.interrupt()
            renderThread?.join(400)
        } catch (_: Throwable) {
            // Ignore shutdown interruption
        }
        renderThread = null
    }

    override fun handleInput(event: SurfaceInputEvent) {
        val surfaceId = activeSurfaceId
        if (surfaceId.isEmpty()) return

        when (event.type) {
            SurfaceWire.INPUT_POINTER_DOWN -> {
                pinchBaseZoom = null
                NativeChartsStore.updateScrub(surfaceId, true, event.x.toDouble(), event.y.toDouble())
            }
            SurfaceWire.INPUT_POINTER_MOVE -> {
                NativeChartsStore.updateScrub(surfaceId, true, event.x.toDouble(), event.y.toDouble())
            }
            SurfaceWire.INPUT_POINTER_UP, SurfaceWire.INPUT_POINTER_CANCEL -> {
                pinchBaseZoom = null
                NativeChartsStore.updateScrub(surfaceId, false, event.x.toDouble(), event.y.toDouble())
            }
            SurfaceWire.INPUT_PINCH -> {
                val baseZoom = pinchBaseZoom ?: NativeChartsStore.currentZoom(surfaceId)
                pinchBaseZoom = baseZoom
                NativeChartsStore.applyPinch(surfaceId, baseZoom, event.param1.toDouble())
            }
        }
    }

    override fun handleCommand(command: String, payload: Map<String, String>): Map<String, Any>? {
        val surfaceId = activeSurfaceId
        if (surfaceId.isEmpty()) return null

        return when (command) {
            "setChartType" -> {
                val chartType = NativeChartType.parse(payload["chartType"])
                NativeChartsStore.setChartType(surfaceId, chartType)
                mapOf("chartType" to chartType.wireName)
            }
            "setAppearance" -> {
                val showGrid = payload["showGrid"]?.let { it != "false" && it != "0" }
                NativeChartsStore.setAppearance(surfaceId, payload["accentHex"], showGrid)
                mapOf("ok" to true)
            }
            "setViewport" -> {
                NativeChartsStore.setViewport(
                    surfaceId,
                    payload["zoom"]?.toDoubleOrNull(),
                    payload["panOffset"]?.toDoubleOrNull()
                )
                mapOf("ok" to true)
            }
            "generateDemoData" -> {
                val count = payload["count"]?.toIntOrNull() ?: 10_000
                val chartType = payload["chartType"]?.let { NativeChartType.parse(it) }
                val total = NativeChartsStore.generateDemoData(surfaceId, count, chartType)
                mapOf("count" to total)
            }
            "appendPoint" -> {
                val value = payload["value"]?.toDoubleOrNull() ?: 0.0
                NativeChartsStore.appendPoint(
                    surfaceId = surfaceId,
                    value = value,
                    timestamp = payload["timestamp"]?.toLongOrNull(),
                    open = payload["open"]?.toDoubleOrNull(),
                    high = payload["high"]?.toDoubleOrNull(),
                    low = payload["low"]?.toDoubleOrNull(),
                    close = payload["close"]?.toDoubleOrNull()
                )
                mapOf("ok" to true)
            }
            "setSeries" -> {
                val chartType = NativeChartType.parse(payload["chartType"])
                val values = (payload["values"] ?: "")
                    .split(",")
                    .mapNotNull { it.trim().toDoubleOrNull() }
                    .map { NativeChartPoint(value = it) }
                val showGrid = payload["showGrid"]?.let { it != "false" && it != "0" }
                NativeChartsStore.setSeries(surfaceId, chartType, values, null, payload["accentHex"], showGrid)
                mapOf("count" to values.size)
            }
            "redraw", "refresh" -> {
                onChartDirty()
                mapOf("ok" to true)
            }
            else -> null
        }
    }

    private fun lockTargetCanvas(surface: Surface): Canvas? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                surface.lockHardwareCanvas()
            } else {
                surface.lockCanvas(null)
            }
        } catch (_: Throwable) {
            try {
                surface.lockCanvas(null)
            } catch (_: Throwable) {
                null
            }
        }
    }

    private fun drawChart(
        canvas: Canvas,
        snapshot: ChartRenderSnapshot,
        width: Int,
        height: Int,
        stackedAlpha: Boolean
    ) {
        val w = width.toFloat()
        val h = height.toFloat()
        val scale = (w / 390f).coerceIn(1f, 2.5f)
        val isSparkline = snapshot.chartType == NativeChartType.SPARKLINE

        if (!stackedAlpha) {
            val bgPaint = Paint().apply {
                shader = LinearGradient(
                    0f,
                    0f,
                    0f,
                    h,
                    Color.rgb(7, 13, 25),
                    Color.rgb(11, 19, 36),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRect(0f, 0f, w, h, bgPaint)
        }

        val padLeft = (if (isSparkline) 8f else 14f) * scale
        val padRight = (if (isSparkline) 8f else 66f) * scale
        val padTop = (if (isSparkline) 8f else 22f) * scale
        val padBottom = (if (isSparkline) 8f else 24f) * scale
        val plotW = max(16f, w - padLeft - padRight)
        val plotH = max(16f, h - padTop - padBottom)

        val isCandle = snapshot.chartType == NativeChartType.CANDLESTICK
        val total = if (isCandle) snapshot.candles.size else snapshot.points.size
        if (total < 2) return

        val window = ChartDecimator.visibleWindow(total, snapshot.viewport.zoom, snapshot.viewport.panOffset)
        if (window.count < 2) return

        val bounds = if (isCandle) {
            ChartDecimator.candleBounds(snapshot.candles, window)
        } else {
            ChartDecimator.scalarBounds(snapshot.points, window)
        }

        fun valueToY(value: Double): Float {
            val norm = ((value - bounds.minValue) / bounds.range).toFloat()
            return padTop + plotH - norm * plotH
        }

        if (snapshot.showGrid && !isSparkline) {
            drawGrid(canvas, padLeft, padTop, plotW, plotH, bounds, scale)
        }

        when (snapshot.chartType) {
            NativeChartType.CANDLESTICK -> {
                drawCandlesticks(canvas, snapshot.candles, window, padLeft, plotW, ::valueToY, scale)
            }
            NativeChartType.BAR -> {
                drawBars(canvas, snapshot.points, window, padLeft, padTop, plotW, plotH, ::valueToY, snapshot.accentColor, scale)
            }
            NativeChartType.LINE, NativeChartType.AREA, NativeChartType.SPARKLINE -> {
                drawLineOrArea(
                    canvas,
                    snapshot.points,
                    window,
                    snapshot.chartType,
                    padLeft,
                    padTop,
                    plotW,
                    plotH,
                    ::valueToY,
                    snapshot.accentColor,
                    scale
                )
            }
        }

        if (!isSparkline) {
            val latest = if (isCandle) {
                snapshot.candles[window.endIndex - 1].close
            } else {
                snapshot.points[window.endIndex - 1].value
            }
            drawLivePriceTag(canvas, padLeft, plotW, valueToY(latest), latest, snapshot.accentColor, scale)
        }

        if (snapshot.viewport.scrubActive && !isSparkline) {
            val pointerX = snapshot.viewport.scrubNormX.toFloat() * w
            val rel = ((pointerX - padLeft) / plotW).coerceIn(0f, 1f)
            val offset = (rel * max(1, window.count - 1)).roundToInt()
            val sampleIdx = (window.startIndex + offset).coerceIn(window.startIndex, window.endIndex - 1)
            val px = padLeft + ((sampleIdx - window.startIndex).toFloat() / max(1, window.count - 1).toFloat()) * plotW
            val value = if (isCandle) snapshot.candles[sampleIdx].close else snapshot.points[sampleIdx].value
            drawCrosshair(canvas, px, valueToY(value), padLeft, padTop, plotW, plotH, value, sampleIdx, snapshot.accentColor, scale)
        }
    }

    private fun drawGrid(
        canvas: Canvas,
        padLeft: Float,
        padTop: Float,
        plotW: Float,
        plotH: Float,
        bounds: ChartValueBounds,
        scale: Float
    ) {
        val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(40, 148, 163, 184)
            strokeWidth = max(1f, 0.75f * scale)
        }
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(215, 148, 163, 184)
            textSize = 10.5f * scale
            typeface = Typeface.MONOSPACE
        }

        val rows = 4
        for (row in 0..rows) {
            val ratio = row.toFloat() / rows.toFloat()
            val y = padTop + ratio * plotH
            canvas.drawLine(padLeft, y, padLeft + plotW, y, linePaint)
            val labelVal = bounds.maxValue - ratio.toDouble() * bounds.range
            canvas.drawText(
                ChartDecimator.formatAxisLabel(labelVal),
                padLeft + plotW + 6f * scale,
                y + textPaint.textSize * 0.35f,
                textPaint
            )
        }

        val cols = 4
        for (col in 1 until cols) {
            val x = padLeft + (col.toFloat() / cols.toFloat()) * plotW
            canvas.drawLine(x, padTop, x, padTop + plotH, linePaint)
        }
    }

    private fun drawLineOrArea(
        canvas: Canvas,
        points: List<NativeChartPoint>,
        window: ChartIndexWindow,
        chartType: NativeChartType,
        padLeft: Float,
        padTop: Float,
        plotW: Float,
        plotH: Float,
        valueToY: (Double) -> Float,
        accentColor: Int,
        scale: Float
    ) {
        val visibleLen = window.count
        val maxBuckets = max(32, plotW.toInt())
        val xs = ArrayList<Float>(min(visibleLen, maxBuckets * 2))
        val ys = ArrayList<Float>(min(visibleLen, maxBuckets * 2))

        if (visibleLen <= maxBuckets * 2) {
            val denom = max(1, visibleLen - 1).toFloat()
            for (idx in window.startIndex until window.endIndex) {
                xs.add(padLeft + ((idx - window.startIndex).toFloat() / denom) * plotW)
                ys.add(valueToY(points[idx].value))
            }
        } else {
            val bucketSize = visibleLen.toDouble() / maxBuckets.toDouble()
            for (bucket in 0 until maxBuckets) {
                val bStart = window.startIndex + floor(bucket * bucketSize).toInt()
                val bEnd = min(window.endIndex, max(bStart + 1, window.startIndex + floor((bucket + 1) * bucketSize).toInt()))
                var lo = Double.POSITIVE_INFINITY
                var hi = Double.NEGATIVE_INFINITY
                var loIdx = bStart
                var hiIdx = bStart
                for (idx in bStart until bEnd) {
                    val v = points[idx].value
                    if (v < lo) {
                        lo = v
                        loIdx = idx
                    }
                    if (v > hi) {
                        hi = v
                        hiIdx = idx
                    }
                }
                val x = padLeft + ((bucket + 0.5f) / maxBuckets.toFloat()) * plotW
                if (loIdx <= hiIdx) {
                    xs.add(x); ys.add(valueToY(lo))
                    xs.add(x); ys.add(valueToY(hi))
                } else {
                    xs.add(x); ys.add(valueToY(hi))
                    xs.add(x); ys.add(valueToY(lo))
                }
            }
        }

        if (xs.size < 2) return

        val linePath = Path().apply {
            moveTo(xs[0], ys[0])
            for (i in 1 until xs.size) {
                lineTo(xs[i], ys[i])
            }
        }

        if (chartType == NativeChartType.AREA) {
            val fillPath = Path(linePath).apply {
                lineTo(xs[xs.lastIndex], padTop + plotH)
                lineTo(xs[0], padTop + plotH)
                close()
            }
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                shader = LinearGradient(
                    0f,
                    padTop,
                    0f,
                    padTop + plotH,
                    ChartDecimator.withAlpha(accentColor, 108),
                    ChartDecimator.withAlpha(accentColor, 6),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawPath(fillPath, fillPaint)
        }

        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = accentColor
            strokeWidth = (if (chartType == NativeChartType.SPARKLINE) 1.8f else 2.1f) * scale
            strokeJoin = Paint.Join.ROUND
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawPath(linePath, strokePaint)

        val lastX = xs[xs.lastIndex]
        val lastY = ys[ys.lastIndex]
        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ChartDecimator.withAlpha(accentColor, 90)
        }
        val corePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
        }
        canvas.drawCircle(lastX, lastY, 4.2f * scale, haloPaint)
        canvas.drawCircle(lastX, lastY, 2.2f * scale, corePaint)
    }

    private fun drawCandlesticks(
        canvas: Canvas,
        candles: List<NativeCandlePoint>,
        window: ChartIndexWindow,
        padLeft: Float,
        plotW: Float,
        valueToY: (Double) -> Float,
        scale: Float
    ) {
        val visibleLen = window.count
        val maxBars = (plotW / (6f * scale)).toInt().coerceIn(12, 180)
        val step = max(1.0, visibleLen.toDouble() / maxBars.toDouble())
        val barCount = max(1, min(visibleLen, (visibleLen.toDouble() / step).toInt()))
        val slotW = plotW / barCount.toFloat()
        val bodyW = max(2f * scale, slotW * 0.64f)

        val wickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = max(1f, 1.25f * scale)
        }
        val bodyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
        }

        for (bar in 0 until barCount) {
            val s0 = window.startIndex + floor(bar * step).toInt()
            val s1 = min(window.endIndex, max(s0 + 1, window.startIndex + floor((bar + 1) * step).toInt()))
            val openVal = candles[s0].open
            val closeVal = candles[s1 - 1].close
            var highVal = Double.NEGATIVE_INFINITY
            var lowVal = Double.POSITIVE_INFINITY
            for (idx in s0 until s1) {
                if (candles[idx].high > highVal) highVal = candles[idx].high
                if (candles[idx].low < lowVal) lowVal = candles[idx].low
            }

            val cx = padLeft + (bar + 0.5f) * slotW
            val yHigh = valueToY(highVal)
            val yLow = valueToY(lowVal)
            val yOpen = valueToY(openVal)
            val yClose = valueToY(closeVal)
            val color = if (closeVal >= openVal) ChartDecimator.BULLISH_COLOR else ChartDecimator.BEARISH_COLOR

            wickPaint.color = color
            bodyPaint.color = color
            canvas.drawLine(cx, yHigh, cx, yLow, wickPaint)

            val top = min(yOpen, yClose)
            val bodyH = max(1.5f * scale, abs(yClose - yOpen))
            canvas.drawRect(cx - bodyW * 0.5f, top, cx + bodyW * 0.5f, top + bodyH, bodyPaint)
        }
    }

    private fun drawBars(
        canvas: Canvas,
        points: List<NativeChartPoint>,
        window: ChartIndexWindow,
        padLeft: Float,
        padTop: Float,
        plotW: Float,
        plotH: Float,
        valueToY: (Double) -> Float,
        accentColor: Int,
        scale: Float
    ) {
        val visibleLen = window.count
        val maxBars = (plotW / (6f * scale)).toInt().coerceIn(12, 160)
        val step = max(1.0, visibleLen.toDouble() / maxBars.toDouble())
        val barCount = max(1, min(visibleLen, (visibleLen.toDouble() / step).toInt()))
        val slotW = plotW / barCount.toFloat()
        val barW = max(2f * scale, slotW * 0.68f)
        val bottomY = padTop + plotH

        val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            shader = LinearGradient(
                0f,
                padTop,
                0f,
                bottomY,
                ChartDecimator.withAlpha(accentColor, 240),
                ChartDecimator.withAlpha(accentColor, 72),
                Shader.TileMode.CLAMP
            )
        }

        for (bar in 0 until barCount) {
            val s0 = window.startIndex + floor(bar * step).toInt()
            val s1 = min(window.endIndex, max(s0 + 1, window.startIndex + floor((bar + 1) * step).toInt()))
            var sum = 0.0
            for (idx in s0 until s1) {
                sum += points[idx].value
            }
            val avg = sum / max(1, s1 - s0).toDouble()
            val topY = valueToY(avg)
            val leftX = padLeft + (bar + 0.5f) * slotW - barW * 0.5f
            canvas.drawRect(leftX, topY, leftX + barW, max(topY + 2f * scale, bottomY), barPaint)
        }
    }

    private fun drawLivePriceTag(
        canvas: Canvas,
        padLeft: Float,
        plotW: Float,
        latestY: Float,
        value: Double,
        accentColor: Int,
        scale: Float
    ) {
        val dashPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ChartDecimator.withAlpha(accentColor, 115)
            strokeWidth = 1f * scale
            pathEffect = DashPathEffect(floatArrayOf(4f * scale, 4f * scale), 0f)
        }
        canvas.drawLine(padLeft, latestY, padLeft + plotW, latestY, dashPaint)

        val pillX = padLeft + plotW + 3f * scale
        val pillW = 58f * scale
        val pillH = 18f * scale
        val pillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accentColor }
        canvas.drawRect(pillX, latestY - pillH * 0.5f, pillX + pillW, latestY + pillH * 0.5f, pillPaint)

        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(6, 16, 31)
            textSize = 10f * scale
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
        }
        canvas.drawText(
            ChartDecimator.formatAxisLabel(value),
            pillX + 4f * scale,
            latestY + textPaint.textSize * 0.35f,
            textPaint
        )
    }

    private fun drawCrosshair(
        canvas: Canvas,
        px: Float,
        py: Float,
        padLeft: Float,
        padTop: Float,
        plotW: Float,
        plotH: Float,
        value: Double,
        sampleIdx: Int,
        accentColor: Int,
        scale: Float
    ) {
        val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(145, 226, 232, 240)
            strokeWidth = 1f * scale
            pathEffect = DashPathEffect(floatArrayOf(3f * scale, 3f * scale), 0f)
        }
        canvas.drawLine(px, padTop, px, padTop + plotH, linePaint)
        canvas.drawLine(padLeft, py, padLeft + plotW, py, linePaint)

        val dotFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accentColor }
        val dotStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = Color.WHITE
            strokeWidth = 1.5f * scale
        }
        canvas.drawCircle(px, py, 4.8f * scale, dotFill)
        canvas.drawCircle(px, py, 4.8f * scale, dotStroke)

        val label = "#$sampleIdx  ${ChartDecimator.formatAxisLabel(value)}"
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(248, 250, 252)
            textSize = 11f * scale
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val boxW = max(92f * scale, textPaint.measureText(label) + 16f * scale)
        val boxH = 22f * scale
        val boxX = (px - boxW * 0.5f).coerceIn(padLeft + 4f * scale, padLeft + plotW - boxW - 4f * scale)
        val boxY = max(padTop + 4f * scale, py - boxH - 12f * scale)

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(235, 15, 23, 42) }
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = ChartDecimator.withAlpha(accentColor, 190)
            strokeWidth = 1f * scale
        }
        canvas.drawRect(boxX, boxY, boxX + boxW, boxY + boxH, bgPaint)
        canvas.drawRect(boxX, boxY, boxX + boxW, boxY + boxH, borderPaint)
        canvas.drawText(label, boxX + boxW * 0.5f, boxY + boxH * 0.5f + textPaint.textSize * 0.35f, textPaint)
    }
}
