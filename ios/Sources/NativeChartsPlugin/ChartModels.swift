import Accelerate
import CoreGraphics
import Foundation

public enum NativeChartType: String, Sendable {
    case line
    case area
    case candlestick
    case bar
    case sparkline

    public static func parse(_ raw: String?) -> NativeChartType {
        guard let raw = raw else { return .area }
        return NativeChartType(rawValue: raw.lowercased()) ?? .area
    }
}

public struct NativeChartPoint: Sendable {
    public let value: Double
    public let timestamp: Double
    public let label: String?

    public init(value: Double, timestamp: Double = 0, label: String? = nil) {
        self.value = value
        self.timestamp = timestamp
        self.label = label
    }
}

public struct NativeCandlePoint: Sendable {
    public let open: Double
    public let high: Double
    public let low: Double
    public let close: Double
    public let timestamp: Double
    public let volume: Double

    public init(
        open: Double,
        high: Double,
        low: Double,
        close: Double,
        timestamp: Double = 0,
        volume: Double = 0
    ) {
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.timestamp = timestamp
        self.volume = volume
    }
}

public struct ChartColorRGBA: Sendable {
    public let red: CGFloat
    public let green: CGFloat
    public let blue: CGFloat
    public let alpha: CGFloat

    public static let defaultAccent = ChartColorRGBA(red: 0.133, green: 0.827, blue: 0.933, alpha: 1.0)
    public static let bullish = ChartColorRGBA(red: 0.063, green: 0.725, blue: 0.506, alpha: 1.0)
    public static let bearish = ChartColorRGBA(red: 0.957, green: 0.247, blue: 0.369, alpha: 1.0)

    public static func fromHex(_ hex: String?) -> ChartColorRGBA {
        guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return defaultAccent
        }
        let cleaned = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        var parsed: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&parsed) else {
            return defaultAccent
        }
        if cleaned.count == 6 {
            let redVal = CGFloat((parsed >> 16) & 0xFF) / 255.0
            let greenVal = CGFloat((parsed >> 8) & 0xFF) / 255.0
            let blueVal = CGFloat(parsed & 0xFF) / 255.0
            return ChartColorRGBA(red: redVal, green: greenVal, blue: blueVal, alpha: 1.0)
        }
        if cleaned.count == 3 {
            let redNibble = (parsed >> 8) & 0xF
            let greenNibble = (parsed >> 4) & 0xF
            let blueNibble = parsed & 0xF
            return ChartColorRGBA(
                red: CGFloat(redNibble * 17) / 255.0,
                green: CGFloat(greenNibble * 17) / 255.0,
                blue: CGFloat(blueNibble * 17) / 255.0,
                alpha: 1.0
            )
        }
        return defaultAccent
    }

    public func withAlpha(_ nextAlpha: CGFloat) -> ChartColorRGBA {
        ChartColorRGBA(red: red, green: green, blue: blue, alpha: nextAlpha)
    }

    public func cgColor(in space: CGColorSpace) -> CGColor {
        let components: [CGFloat] = [red, green, blue, alpha]
        return CGColor(colorSpace: space, components: components) ?? CGColor(gray: 1.0, alpha: alpha)
    }
}

public struct ChartViewport: Sendable {
    public var zoom: Double
    public var panOffset: Double
    public var scrubActive: Bool
    public var scrubNormX: Double
    public var scrubNormY: Double

    public init(
        zoom: Double = 1.0,
        panOffset: Double = 1.0,
        scrubActive: Bool = false,
        scrubNormX: Double = 0.5,
        scrubNormY: Double = 0.5
    ) {
        self.zoom = zoom
        self.panOffset = panOffset
        self.scrubActive = scrubActive
        self.scrubNormX = scrubNormX
        self.scrubNormY = scrubNormY
    }
}

public struct ChartRenderSnapshot: Sendable {
    public let chartType: NativeChartType
    public let points: [NativeChartPoint]
    public let candles: [NativeCandlePoint]
    public let accent: ChartColorRGBA
    public let showGrid: Bool
    public let viewport: ChartViewport
    public let revision: UInt64
}

public struct ChartIndexWindow: Sendable {
    public let startIndex: Int
    public let endIndex: Int

    public var count: Int {
        max(0, endIndex - startIndex)
    }
}

public struct ChartValueBounds: Sendable {
    public let minValue: Double
    public let maxValue: Double

    public var range: Double {
        max(1e-6, maxValue - minValue)
    }
}

public enum ChartDataGenerator {
    public static func generate(count requestedCount: Int) -> ([NativeChartPoint], [NativeCandlePoint]) {
        let safeCount = max(32, min(100_000, requestedCount))
        var points: [NativeChartPoint] = []
        var candles: [NativeCandlePoint] = []
        points.reserveCapacity(safeCount)
        candles.reserveCapacity(safeCount)

        let nowMs = Date().timeIntervalSince1970 * 1000.0
        var price = 148.5
        var seed: UInt32 = 0x5F3759DF

        func nextUnit() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed) / Double(UInt32.max)
        }

        for idx in 0..<safeCount {
            let progress = Double(idx) / Double(safeCount)
            let trend = sin(progress * Double.pi * 6.0) * 0.14 + cos(progress * Double.pi * 19.0) * 0.09
            let volatility = 0.45 + 0.55 * abs(sin(progress * Double.pi * 11.0))
            let shock = (nextUnit() - 0.495) * 1.45 * volatility
            let openVal = price
            let closeVal = max(12.0, openVal + trend + shock)
            let wickUp = abs(nextUnit() * 0.85 * volatility)
            let wickDown = abs(nextUnit() * 0.85 * volatility)
            let highVal = max(openVal, closeVal) + wickUp
            let lowVal = max(8.0, min(openVal, closeVal) - wickDown)
            let timestamp = nowMs - Double(safeCount - idx) * 1000.0
            let volume = 200.0 + nextUnit() * 1800.0

            points.append(NativeChartPoint(value: closeVal, timestamp: timestamp))
            candles.append(
                NativeCandlePoint(
                    open: openVal,
                    high: highVal,
                    low: lowVal,
                    close: closeVal,
                    timestamp: timestamp,
                    volume: volume
                )
            )
            price = closeVal
        }
        return (points, candles)
    }

    public static func deriveCandles(from points: [NativeChartPoint]) -> [NativeCandlePoint] {
        var output: [NativeCandlePoint] = []
        output.reserveCapacity(points.count)
        for idx in 0..<points.count {
            let value = points[idx].value
            let openVal = idx > 0 ? points[idx - 1].value : value
            let spread = max(abs(value - openVal) * 0.35, abs(value) * 0.002, 0.05)
            output.append(
                NativeCandlePoint(
                    open: openVal,
                    high: max(openVal, value) + spread,
                    low: min(openVal, value) - spread,
                    close: value,
                    timestamp: points[idx].timestamp
                )
            )
        }
        return output
    }
}

public enum ChartDecimator {
    public static func visibleWindow(total: Int, zoom: Double, panOffset: Double) -> ChartIndexWindow {
        guard total > 1 else { return ChartIndexWindow(startIndex: 0, endIndex: total) }
        let clampedZoom = max(1.0, min(64.0, zoom))
        let clampedPan = max(0.0, min(1.0, panOffset))
        let visibleCount = max(8, min(total, Int((Double(total) / clampedZoom).rounded())))
        let maxStart = max(0, total - visibleCount)
        let startIdx = Int((Double(maxStart) * clampedPan).rounded())
        return ChartIndexWindow(startIndex: startIdx, endIndex: min(total, startIdx + visibleCount))
    }

    public static func scalarBounds(points: [NativeChartPoint], window: ChartIndexWindow) -> ChartValueBounds {
        let count = window.count
        guard count > 0 else { return ChartValueBounds(minValue: 0, maxValue: 1) }

        var values = [Double](repeating: 0, count: count)
        for offset in 0..<count {
            values[offset] = points[window.startIndex + offset].value
        }

        var minVal = Double.greatestFiniteMagnitude
        var maxVal = -Double.greatestFiniteMagnitude
        vDSP_minvD(values, 1, &minVal, vDSP_Length(count))
        vDSP_maxvD(values, 1, &maxVal, vDSP_Length(count))

        return paddedBounds(rawMin: minVal, rawMax: maxVal)
    }

    public static func candleBounds(candles: [NativeCandlePoint], window: ChartIndexWindow) -> ChartValueBounds {
        guard window.count > 0 else { return ChartValueBounds(minValue: 0, maxValue: 1) }
        var minVal = Double.greatestFiniteMagnitude
        var maxVal = -Double.greatestFiniteMagnitude
        for idx in window.startIndex..<window.endIndex {
            let candle = candles[idx]
            if candle.low < minVal { minVal = candle.low }
            if candle.high > maxVal { maxVal = candle.high }
        }
        return paddedBounds(rawMin: minVal, rawMax: maxVal)
    }

    private static func paddedBounds(rawMin: Double, rawMax: Double) -> ChartValueBounds {
        let span = rawMax - rawMin
        let pad = span > 1e-6 ? span * 0.08 : max(1.0, abs(rawMax) * 0.05)
        return ChartValueBounds(minValue: rawMin - pad, maxValue: rawMax + pad)
    }

    public static func formatAxisLabel(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1_000_000 {
            return String(format: "%.2fM", value / 1_000_000.0)
        }
        if magnitude >= 10_000 {
            return String(format: "%.1fk", value / 1_000.0)
        }
        if magnitude >= 100 {
            return String(format: "%.1f", value)
        }
        return String(format: "%.2f", value)
    }
}
