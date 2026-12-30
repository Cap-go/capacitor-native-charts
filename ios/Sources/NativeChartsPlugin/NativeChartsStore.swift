import Foundation

public protocol NativeChartsDirtyNotifiable: AnyObject {
    func markChartDirty()
}

private final class ChartSurfaceRecord {
    var chartType: NativeChartType = .area
    var points: [NativeChartPoint] = []
    var candles: [NativeCandlePoint] = []
    var accent: ChartColorRGBA = .defaultAccent
    var showGrid = true
    var viewport = ChartViewport()
    var revision: UInt64 = 1
    weak var producer: NativeChartsDirtyNotifiable?

    init() {
        let generated = ChartDataGenerator.generate(count: 2_000)
        self.points = generated.0
        self.candles = generated.1
    }
}

public final class NativeChartsStore {
    public static let shared = NativeChartsStore()

    private let lock = NSLock()
    private var records: [String: ChartSurfaceRecord] = [:]
    private let maxSamples = 100_000

    private init() {}

    public func attach(
        surfaceId: String,
        producer: NativeChartsDirtyNotifiable,
        options: [String: String]
    ) {
        lock.lock()
        let record = records[surfaceId] ?? ChartSurfaceRecord()
        records[surfaceId] = record
        record.producer = producer

        if let rawType = options["chartType"] {
            record.chartType = NativeChartType.parse(rawType)
        }
        if let rawAccent = options["accentHex"] {
            record.accent = ChartColorRGBA.fromHex(rawAccent)
        }
        if let rawGrid = options["showGrid"] {
            record.showGrid = rawGrid != "false" && rawGrid != "0"
        }
        if let rawZoom = options["zoom"], let zoomVal = Double(rawZoom) {
            record.viewport.zoom = max(1.0, min(64.0, zoomVal))
        }
        if let rawPan = options["panOffset"], let panVal = Double(rawPan) {
            record.viewport.panOffset = max(0.0, min(1.0, panVal))
        }
        if let rawDemo = options["demoCount"], let countVal = Int(rawDemo), record.revision == 1 {
            let generated = ChartDataGenerator.generate(count: countVal)
            record.points = generated.0
            record.candles = generated.1
        }
        record.revision &+= 1
        lock.unlock()
        producer.markChartDirty()
    }

    public func detach(surfaceId: String, producer: NativeChartsDirtyNotifiable) {
        lock.lock()
        if let record = records[surfaceId], record.producer === producer {
            record.producer = nil
        }
        lock.unlock()
    }

    public func setSeries(
        surfaceId: String,
        chartType: NativeChartType,
        points: [NativeChartPoint],
        candles: [NativeCandlePoint]?,
        accentHex: String?,
        showGrid: Bool?
    ) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            record.chartType = chartType
            record.points = points
            if let candles = candles, !candles.isEmpty {
                record.candles = candles
            } else {
                record.candles = ChartDataGenerator.deriveCandles(from: points)
            }
            if let accentHex = accentHex {
                record.accent = ChartColorRGBA.fromHex(accentHex)
            }
            if let showGrid = showGrid {
                record.showGrid = showGrid
            }
        }
        notifier?.markChartDirty()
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
        let notifier = mutate(surfaceId: surfaceId) { record in
            let timeMs = timestamp ?? (Date().timeIntervalSince1970 * 1000.0)
            let previous = record.points.last?.value ?? value
            let openVal = open ?? previous
            let closeVal = close ?? value
            let highVal = high ?? max(openVal, closeVal)
            let lowVal = low ?? min(openVal, closeVal)

            record.points.append(NativeChartPoint(value: value, timestamp: timeMs))
            record.candles.append(
                NativeCandlePoint(
                    open: openVal,
                    high: highVal,
                    low: lowVal,
                    close: closeVal,
                    timestamp: timeMs
                )
            )
            if record.points.count > maxSamples {
                record.points.removeFirst(record.points.count - maxSamples)
            }
            if record.candles.count > maxSamples {
                record.candles.removeFirst(record.candles.count - maxSamples)
            }
        }
        notifier?.markChartDirty()
    }

    public func setViewport(surfaceId: String, zoom: Double?, panOffset: Double?) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            if let zoom = zoom, zoom.isFinite {
                record.viewport.zoom = max(1.0, min(64.0, zoom))
            }
            if let panOffset = panOffset, panOffset.isFinite {
                record.viewport.panOffset = max(0.0, min(1.0, panOffset))
            }
        }
        notifier?.markChartDirty()
    }

    public func setChartType(surfaceId: String, chartType: NativeChartType) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            record.chartType = chartType
        }
        notifier?.markChartDirty()
    }

    public func setAppearance(surfaceId: String, accentHex: String?, showGrid: Bool?) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            if let accentHex = accentHex {
                record.accent = ChartColorRGBA.fromHex(accentHex)
            }
            if let showGrid = showGrid {
                record.showGrid = showGrid
            }
        }
        notifier?.markChartDirty()
    }

    public func generateDemoData(surfaceId: String, count: Int, chartType: NativeChartType?) -> Int {
        let generated = ChartDataGenerator.generate(count: count)
        let notifier = mutate(surfaceId: surfaceId) { record in
            record.points = generated.0
            record.candles = generated.1
            if let chartType = chartType {
                record.chartType = chartType
            }
            record.viewport.zoom = 1.0
            record.viewport.panOffset = 1.0
        }
        notifier?.markChartDirty()
        return generated.0.count
    }

    public func updateScrub(surfaceId: String, active: Bool, normX: Double, normY: Double) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            record.viewport.scrubActive = active
            record.viewport.scrubNormX = max(0.0, min(1.0, normX))
            record.viewport.scrubNormY = max(0.0, min(1.0, normY))
        }
        notifier?.markChartDirty()
    }

    public func applyPinch(surfaceId: String, baseZoom: Double, scale: Double) {
        let notifier = mutate(surfaceId: surfaceId) { record in
            record.viewport.zoom = max(1.0, min(64.0, baseZoom * scale))
            record.viewport.scrubActive = false
        }
        notifier?.markChartDirty()
    }

    public func currentZoom(surfaceId: String) -> Double {
        lock.lock()
        defer { lock.unlock() }
        return records[surfaceId]?.viewport.zoom ?? 1.0
    }

    public func snapshot(for surfaceId: String) -> ChartRenderSnapshot {
        lock.lock()
        let record = records[surfaceId] ?? ChartSurfaceRecord()
        records[surfaceId] = record
        let snap = ChartRenderSnapshot(
            chartType: record.chartType,
            points: record.points,
            candles: record.candles,
            accent: record.accent,
            showGrid: record.showGrid,
            viewport: record.viewport,
            revision: record.revision
        )
        lock.unlock()
        return snap
    }

    private func mutate(
        surfaceId: String,
        _ body: (ChartSurfaceRecord) -> Void
    ) -> NativeChartsDirtyNotifiable? {
        lock.lock()
        let record = records[surfaceId] ?? ChartSurfaceRecord()
        records[surfaceId] = record
        body(record)
        record.revision &+= 1
        let producer = record.producer
        lock.unlock()
        return producer
    }
}
