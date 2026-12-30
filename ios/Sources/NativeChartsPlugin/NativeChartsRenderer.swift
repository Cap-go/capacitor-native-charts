import CoreGraphics
import CoreText
import CoreVideo
import Foundation

private struct ChartPlotGeometry {
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let padLeft: CGFloat
    let padRight: CGFloat
    let padTop: CGFloat
    let padBottom: CGFloat
    let plotWidth: CGFloat
    let plotHeight: CGFloat

    init(width: Int, height: Int, isSparkline: Bool) {
        let widthFloat = CGFloat(width)
        let heightFloat = CGFloat(height)
        let scaleFactor = max(1.0, min(2.5, widthFloat / 390.0))
        self.width = widthFloat
        self.height = heightFloat
        self.scale = scaleFactor
        self.padLeft = (isSparkline ? 8.0 : 14.0) * scaleFactor
        self.padRight = (isSparkline ? 8.0 : 66.0) * scaleFactor
        self.padTop = (isSparkline ? 8.0 : 22.0) * scaleFactor
        self.padBottom = (isSparkline ? 8.0 : 24.0) * scaleFactor
        self.plotWidth = max(16.0, widthFloat - padLeft - padRight)
        self.plotHeight = max(16.0, heightFloat - padTop - padBottom)
    }

    func valueToY(_ value: Double, bounds: ChartValueBounds) -> CGFloat {
        let normalized = (value - bounds.minValue) / bounds.range
        return padTop + plotHeight - CGFloat(normalized) * plotHeight
    }
}

internal final class NativeChartsRenderer {
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    func render(
        snapshot: ChartRenderSnapshot,
        into pixelBuffer: CVPixelBuffer,
        width: Int,
        height: Int,
        stackedAlpha: Bool
    ) {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let codedHeight = stackedAlpha ? height * 2 : height
        memset(baseAddress, 0, bytesPerRow * codedHeight)

        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return }

        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1.0, y: -1.0)

        let isSparkline = snapshot.chartType == .sparkline
        let geometry = ChartPlotGeometry(width: width, height: height, isSparkline: isSparkline)

        if !stackedAlpha {
            drawBackground(in: context, geometry: geometry)
        }

        drawSeriesContent(snapshot: snapshot, in: context, geometry: geometry)

        if stackedAlpha {
            extractStackedAlpha(
                baseAddress: baseAddress,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow
            )
        }
    }

    private func drawBackground(in context: CGContext, geometry: ChartPlotGeometry) {
        let topColor = ChartColorRGBA(red: 0.027, green: 0.051, blue: 0.098, alpha: 1.0).cgColor(in: colorSpace)
        let bottomColor = ChartColorRGBA(red: 0.043, green: 0.075, blue: 0.141, alpha: 1.0).cgColor(in: colorSpace)
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: [topColor, bottomColor] as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: geometry.height),
                options: []
            )
        }
    }

    private func drawSeriesContent(
        snapshot: ChartRenderSnapshot,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let isCandle = snapshot.chartType == .candlestick
        let total = isCandle ? snapshot.candles.count : snapshot.points.count
        guard total >= 2 else { return }

        let window = ChartDecimator.visibleWindow(
            total: total,
            zoom: snapshot.viewport.zoom,
            panOffset: snapshot.viewport.panOffset
        )
        guard window.count >= 2 else { return }

        let bounds = isCandle
            ? ChartDecimator.candleBounds(candles: snapshot.candles, window: window)
            : ChartDecimator.scalarBounds(points: snapshot.points, window: window)

        if snapshot.showGrid && snapshot.chartType != .sparkline {
            drawGrid(in: context, geometry: geometry, bounds: bounds)
        }

        switch snapshot.chartType {
        case .candlestick:
            drawCandlesticks(candles: snapshot.candles, window: window, bounds: bounds, in: context, geometry: geometry)
        case .bar:
            drawBars(points: snapshot.points, window: window, bounds: bounds, accent: snapshot.accent, in: context, geometry: geometry)
        case .line, .area, .sparkline:
            drawLineOrArea(
                points: snapshot.points,
                window: window,
                bounds: bounds,
                chartType: snapshot.chartType,
                accent: snapshot.accent,
                in: context,
                geometry: geometry
            )
        }

        if snapshot.chartType != .sparkline {
            let latestValue = isCandle ? snapshot.candles[window.endIndex - 1].close : snapshot.points[window.endIndex - 1].value
            drawLiveTag(value: latestValue, bounds: bounds, accent: snapshot.accent, in: context, geometry: geometry)
        }

        if snapshot.viewport.scrubActive && snapshot.chartType != .sparkline {
            drawCrosshair(snapshot: snapshot, window: window, bounds: bounds, in: context, geometry: geometry)
        }
    }

    private func drawGrid(in context: CGContext, geometry: ChartPlotGeometry, bounds: ChartValueBounds) {
        let gridColor = ChartColorRGBA(red: 0.58, green: 0.64, blue: 0.72, alpha: 0.16).cgColor(in: colorSpace)
        let textColor = ChartColorRGBA(red: 0.58, green: 0.64, blue: 0.72, alpha: 0.85).cgColor(in: colorSpace)

        context.saveGState()
        context.setStrokeColor(gridColor)
        context.setLineWidth(max(1.0, 0.75 * geometry.scale))

        let rowCount = 4
        for row in 0...rowCount {
            let ratio = CGFloat(row) / CGFloat(rowCount)
            let posY = geometry.padTop + ratio * geometry.plotHeight
            context.move(to: CGPoint(x: geometry.padLeft, y: posY))
            context.addLine(to: CGPoint(x: geometry.padLeft + geometry.plotWidth, y: posY))
            context.strokePath()

            let labelVal = bounds.maxValue - Double(ratio) * bounds.range
            drawText(
                ChartDecimator.formatAxisLabel(labelVal),
                at: CGPoint(x: geometry.padLeft + geometry.plotWidth + 6.0 * geometry.scale, y: posY),
                fontSize: 10.5 * geometry.scale,
                color: textColor,
                centered: false,
                in: context
            )
        }

        let colCount = 4
        for col in 1..<colCount {
            let posX = geometry.padLeft + (CGFloat(col) / CGFloat(colCount)) * geometry.plotWidth
            context.move(to: CGPoint(x: posX, y: geometry.padTop))
            context.addLine(to: CGPoint(x: posX, y: geometry.padTop + geometry.plotHeight))
            context.strokePath()
        }
        context.restoreGState()
    }

    private func decimatedLinePoints(
        points: [NativeChartPoint],
        window: ChartIndexWindow,
        bounds: ChartValueBounds,
        geometry: ChartPlotGeometry
    ) -> [CGPoint] {
        let visibleLen = window.count
        let maxBuckets = max(32, Int(geometry.plotWidth))
        var result: [CGPoint] = []

        if visibleLen <= maxBuckets * 2 {
            result.reserveCapacity(visibleLen)
            let denom = CGFloat(max(1, visibleLen - 1))
            for idx in window.startIndex..<window.endIndex {
                let posX = geometry.padLeft + (CGFloat(idx - window.startIndex) / denom) * geometry.plotWidth
                let posY = geometry.valueToY(points[idx].value, bounds: bounds)
                result.append(CGPoint(x: posX, y: posY))
            }
            return result
        }

        result.reserveCapacity(maxBuckets * 2)
        let bucketSize = Double(visibleLen) / Double(maxBuckets)
        for bucket in 0..<maxBuckets {
            let startIdx = window.startIndex + Int(Double(bucket) * bucketSize)
            let endIdx = min(window.endIndex, max(startIdx + 1, window.startIndex + Int(Double(bucket + 1) * bucketSize)))
            var lowVal = Double.greatestFiniteMagnitude
            var highVal = -Double.greatestFiniteMagnitude
            var lowIdx = startIdx
            var highIdx = startIdx
            for idx in startIdx..<endIdx {
                let sample = points[idx].value
                if sample < lowVal { lowVal = sample
                    lowIdx = idx }
                if sample > highVal { highVal = sample
                    highIdx = idx }
            }
            let posX = geometry.padLeft + ((CGFloat(bucket) + 0.5) / CGFloat(maxBuckets)) * geometry.plotWidth
            if lowIdx <= highIdx {
                result.append(CGPoint(x: posX, y: geometry.valueToY(lowVal, bounds: bounds)))
                result.append(CGPoint(x: posX, y: geometry.valueToY(highVal, bounds: bounds)))
            } else {
                result.append(CGPoint(x: posX, y: geometry.valueToY(highVal, bounds: bounds)))
                result.append(CGPoint(x: posX, y: geometry.valueToY(lowVal, bounds: bounds)))
            }
        }
        return result
    }

    private func drawLineOrArea(
        points: [NativeChartPoint],
        window: ChartIndexWindow,
        bounds: ChartValueBounds,
        chartType: NativeChartType,
        accent: ChartColorRGBA,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let coords = decimatedLinePoints(points: points, window: window, bounds: bounds, geometry: geometry)
        guard coords.count >= 2 else { return }

        if chartType == .area {
            context.saveGState()
            context.beginPath()
            context.move(to: CGPoint(x: coords[0].x, y: geometry.padTop + geometry.plotHeight))
            for coord in coords {
                context.addLine(to: coord)
            }
            context.addLine(to: CGPoint(x: coords[coords.count - 1].x, y: geometry.padTop + geometry.plotHeight))
            context.closePath()
            context.clip()

            let topFill = accent.withAlpha(0.42).cgColor(in: colorSpace)
            let bottomFill = accent.withAlpha(0.02).cgColor(in: colorSpace)
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: [topFill, bottomFill] as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: geometry.padTop),
                    end: CGPoint(x: 0, y: geometry.padTop + geometry.plotHeight),
                    options: []
                )
            }
            context.restoreGState()
        }

        context.saveGState()
        context.beginPath()
        context.move(to: coords[0])
        for idx in 1..<coords.count {
            context.addLine(to: coords[idx])
        }
        context.setStrokeColor(accent.cgColor(in: colorSpace))
        context.setLineWidth((chartType == .sparkline ? 1.8 : 2.1) * geometry.scale)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.strokePath()

        if let lastCoord = coords.last {
            let haloRadius = 4.2 * geometry.scale
            context.setFillColor(accent.withAlpha(0.35).cgColor(in: colorSpace))
            context.fillEllipse(in: CGRect(
                x: lastCoord.x - haloRadius,
                y: lastCoord.y - haloRadius,
                width: haloRadius * 2.0,
                height: haloRadius * 2.0
            ))
            let coreRadius = 2.2 * geometry.scale
            context.setFillColor(ChartColorRGBA(red: 1, green: 1, blue: 1, alpha: 1).cgColor(in: colorSpace))
            context.fillEllipse(in: CGRect(
                x: lastCoord.x - coreRadius,
                y: lastCoord.y - coreRadius,
                width: coreRadius * 2.0,
                height: coreRadius * 2.0
            ))
        }
        context.restoreGState()
    }

    private func drawCandlesticks(
        candles: [NativeCandlePoint],
        window: ChartIndexWindow,
        bounds: ChartValueBounds,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let visibleLen = window.count
        let maxBars = max(12, min(180, Int(geometry.plotWidth / (6.0 * geometry.scale))))
        let step = max(1.0, Double(visibleLen) / Double(maxBars))
        let barCount = max(1, min(visibleLen, Int(Double(visibleLen) / step)))
        let slotWidth = geometry.plotWidth / CGFloat(barCount)
        let bodyWidth = max(2.0 * geometry.scale, slotWidth * 0.64)

        let bullishColor = ChartColorRGBA.bullish.cgColor(in: colorSpace)
        let bearishColor = ChartColorRGBA.bearish.cgColor(in: colorSpace)

        context.saveGState()
        context.setLineWidth(max(1.0, 1.25 * geometry.scale))

        for barIndex in 0..<barCount {
            let startIdx = window.startIndex + Int(Double(barIndex) * step)
            let endIdx = min(window.endIndex, max(startIdx + 1, window.startIndex + Int(Double(barIndex + 1) * step)))
            let openVal = candles[startIdx].open
            let closeVal = candles[endIdx - 1].close
            var highVal = -Double.greatestFiniteMagnitude
            var lowVal = Double.greatestFiniteMagnitude
            for idx in startIdx..<endIdx {
                if candles[idx].high > highVal { highVal = candles[idx].high }
                if candles[idx].low < lowVal { lowVal = candles[idx].low }
            }

            let centerX = geometry.padLeft + (CGFloat(barIndex) + 0.5) * slotWidth
            let highY = geometry.valueToY(highVal, bounds: bounds)
            let lowY = geometry.valueToY(lowVal, bounds: bounds)
            let openY = geometry.valueToY(openVal, bounds: bounds)
            let closeY = geometry.valueToY(closeVal, bounds: bounds)
            let color = closeVal >= openVal ? bullishColor : bearishColor

            context.setStrokeColor(color)
            context.move(to: CGPoint(x: centerX, y: highY))
            context.addLine(to: CGPoint(x: centerX, y: lowY))
            context.strokePath()

            let topY = min(openY, closeY)
            let bodyHeight = max(1.5 * geometry.scale, abs(closeY - openY))
            context.setFillColor(color)
            context.fill(CGRect(x: centerX - bodyWidth * 0.5, y: topY, width: bodyWidth, height: bodyHeight))
        }
        context.restoreGState()
    }

    private func drawBars(
        points: [NativeChartPoint],
        window: ChartIndexWindow,
        bounds: ChartValueBounds,
        accent: ChartColorRGBA,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let visibleLen = window.count
        let maxBars = max(12, min(160, Int(geometry.plotWidth / (6.0 * geometry.scale))))
        let step = max(1.0, Double(visibleLen) / Double(maxBars))
        let barCount = max(1, min(visibleLen, Int(Double(visibleLen) / step)))
        let slotWidth = geometry.plotWidth / CGFloat(barCount)
        let barWidth = max(2.0 * geometry.scale, slotWidth * 0.68)
        let bottomY = geometry.padTop + geometry.plotHeight

        context.saveGState()
        context.setFillColor(accent.withAlpha(0.82).cgColor(in: colorSpace))

        for barIndex in 0..<barCount {
            let startIdx = window.startIndex + Int(Double(barIndex) * step)
            let endIdx = min(window.endIndex, max(startIdx + 1, window.startIndex + Int(Double(barIndex + 1) * step)))
            var sum = 0.0
            for idx in startIdx..<endIdx {
                sum += points[idx].value
            }
            let avgVal = sum / Double(max(1, endIdx - startIdx))
            let topY = geometry.valueToY(avgVal, bounds: bounds)
            let posX = geometry.padLeft + (CGFloat(barIndex) + 0.5) * slotWidth - barWidth * 0.5
            let barHeight = max(2.0 * geometry.scale, bottomY - topY)
            context.fill(CGRect(x: posX, y: topY, width: barWidth, height: barHeight))
        }
        context.restoreGState()
    }

    private func drawLiveTag(
        value: Double,
        bounds: ChartValueBounds,
        accent: ChartColorRGBA,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let posY = geometry.valueToY(value, bounds: bounds)
        context.saveGState()
        context.setStrokeColor(accent.withAlpha(0.45).cgColor(in: colorSpace))
        context.setLineWidth(1.0 * geometry.scale)
        context.setLineDash(phase: 0, lengths: [4.0 * geometry.scale, 4.0 * geometry.scale])
        context.move(to: CGPoint(x: geometry.padLeft, y: posY))
        context.addLine(to: CGPoint(x: geometry.padLeft + geometry.plotWidth, y: posY))
        context.strokePath()
        context.setLineDash(phase: 0, lengths: [])

        let pillX = geometry.padLeft + geometry.plotWidth + 3.0 * geometry.scale
        let pillWidth = 58.0 * geometry.scale
        let pillHeight = 18.0 * geometry.scale
        context.setFillColor(accent.cgColor(in: colorSpace))
        context.fill(CGRect(x: pillX, y: posY - pillHeight * 0.5, width: pillWidth, height: pillHeight))

        let darkText = ChartColorRGBA(red: 0.024, green: 0.063, blue: 0.122, alpha: 1.0).cgColor(in: colorSpace)
        drawText(
            ChartDecimator.formatAxisLabel(value),
            at: CGPoint(x: pillX + 4.0 * geometry.scale, y: posY),
            fontSize: 10.0 * geometry.scale,
            color: darkText,
            centered: false,
            in: context
        )
        context.restoreGState()
    }

    private func drawCrosshair(
        snapshot: ChartRenderSnapshot,
        window: ChartIndexWindow,
        bounds: ChartValueBounds,
        in context: CGContext,
        geometry: ChartPlotGeometry
    ) {
        let pointerX = CGFloat(snapshot.viewport.scrubNormX) * geometry.width
        let relative = max(0.0, min(1.0, (pointerX - geometry.padLeft) / geometry.plotWidth))
        let offset = Int((Double(relative) * Double(max(1, window.count - 1))).rounded())
        let sampleIdx = max(window.startIndex, min(window.endIndex - 1, window.startIndex + offset))
        let posX = geometry.padLeft + (CGFloat(sampleIdx - window.startIndex) / CGFloat(max(1, window.count - 1))) * geometry.plotWidth
        let sampleVal = snapshot.chartType == .candlestick ? snapshot.candles[sampleIdx].close : snapshot.points[sampleIdx].value
        let posY = geometry.valueToY(sampleVal, bounds: bounds)

        context.saveGState()
        context.setStrokeColor(ChartColorRGBA(red: 0.89, green: 0.91, blue: 0.94, alpha: 0.55).cgColor(in: colorSpace))
        context.setLineWidth(1.0 * geometry.scale)
        context.setLineDash(phase: 0, lengths: [3.0 * geometry.scale, 3.0 * geometry.scale])
        context.move(to: CGPoint(x: posX, y: geometry.padTop))
        context.addLine(to: CGPoint(x: posX, y: geometry.padTop + geometry.plotHeight))
        context.move(to: CGPoint(x: geometry.padLeft, y: posY))
        context.addLine(to: CGPoint(x: geometry.padLeft + geometry.plotWidth, y: posY))
        context.strokePath()
        context.setLineDash(phase: 0, lengths: [])

        let dotRadius = 4.8 * geometry.scale
        let dotRect = CGRect(x: posX - dotRadius, y: posY - dotRadius, width: dotRadius * 2.0, height: dotRadius * 2.0)
        context.setFillColor(snapshot.accent.cgColor(in: colorSpace))
        context.fillEllipse(in: dotRect)
        context.setStrokeColor(ChartColorRGBA(red: 1, green: 1, blue: 1, alpha: 1).cgColor(in: colorSpace))
        context.setLineWidth(1.5 * geometry.scale)
        context.strokeEllipse(in: dotRect)

        let label = "#\(sampleIdx)  \(ChartDecimator.formatAxisLabel(sampleVal))"
        let boxWidth = max(92.0 * geometry.scale, CGFloat(label.count) * 7.2 * geometry.scale + 16.0 * geometry.scale)
        let boxHeight = 22.0 * geometry.scale
        let minBoxX = geometry.padLeft + 4.0 * geometry.scale
        let maxBoxX = geometry.padLeft + geometry.plotWidth - boxWidth - 4.0 * geometry.scale
        let boxX = max(minBoxX, min(maxBoxX, posX - boxWidth * 0.5))
        let boxY = max(geometry.padTop + 4.0 * geometry.scale, posY - boxHeight - 12.0 * geometry.scale)
        let boxRect = CGRect(x: boxX, y: boxY, width: boxWidth, height: boxHeight)

        context.setFillColor(ChartColorRGBA(red: 0.059, green: 0.090, blue: 0.165, alpha: 0.92).cgColor(in: colorSpace))
        context.fill(boxRect)
        context.setStrokeColor(snapshot.accent.withAlpha(0.75).cgColor(in: colorSpace))
        context.setLineWidth(1.0 * geometry.scale)
        context.stroke(boxRect)

        drawText(
            label,
            at: CGPoint(x: boxX + boxWidth * 0.5, y: boxY + boxHeight * 0.5),
            fontSize: 11.0 * geometry.scale,
            color: ChartColorRGBA(red: 0.97, green: 0.98, blue: 0.99, alpha: 1.0).cgColor(in: colorSpace),
            centered: true,
            in: context
        )
        context.restoreGState()
    }

    private func drawText(
        _ text: String,
        at origin: CGPoint,
        fontSize: CGFloat,
        color: CGColor,
        centered: Bool,
        in context: CGContext
    ) {
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, fontSize, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color
        ]
        let attributed = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attributes as CFDictionary)
        guard let attrString = attributed else { return }
        let line = CTLineCreateWithAttributedString(attrString)
        let lineBounds = CTLineGetBoundsWithOptions(line, [])

        context.saveGState()
        context.textMatrix = .identity
        // Counter-flip text since our CoreGraphics context uses top-left Y-down coordinates
        context.translateBy(x: origin.x, y: origin.y)
        context.scaleBy(x: 1.0, y: -1.0)
        let drawX = centered ? -lineBounds.width * 0.5 : 0.0
        let drawY = -lineBounds.height * 0.35
        context.textPosition = CGPoint(x: drawX, y: drawY)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private func extractStackedAlpha(
        baseAddress: UnsafeMutableRawPointer,
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) {
        let ptr = baseAddress.assumingMemoryBound(to: UInt8.self)
        for row in 0..<height {
            let srcRow = ptr + row * bytesPerRow
            let dstRow = ptr + (row + height) * bytesPerRow
            for col in 0..<width {
                let offset = col * 4
                let alphaByte = srcRow[offset + 3]
                if alphaByte > 0 && alphaByte < 255 {
                    let inv = 255.0 / Double(alphaByte)
                    srcRow[offset] = UInt8(min(255, Int(Double(srcRow[offset]) * inv)))
                    srcRow[offset + 1] = UInt8(min(255, Int(Double(srcRow[offset + 1]) * inv)))
                    srcRow[offset + 2] = UInt8(min(255, Int(Double(srcRow[offset + 2]) * inv)))
                }
                srcRow[offset + 3] = 255
                dstRow[offset] = alphaByte
                dstRow[offset + 1] = alphaByte
                dstRow[offset + 2] = alphaByte
                dstRow[offset + 3] = 255
            }
        }
    }
}
