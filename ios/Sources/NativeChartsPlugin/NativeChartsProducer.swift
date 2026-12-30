import CoreGraphics
import CoreVideo
import Foundation
import QuartzCore

#if canImport(CapgoNativeSurfaceCore)
import CapgoNativeSurfaceCore
#elseif canImport(CapgoCapacitorNativeSurface)
import CapgoCapacitorNativeSurface
#endif

public final class NativeChartsProducer: NSObject, NativeSurfaceProducer, NativeChartsDirtyNotifiable {
    public let producerType = "native-charts"

    private let renderQueue = DispatchQueue(label: "app.capgo.nativecharts.render", qos: .userInteractive)
    private let renderer = NativeChartsRenderer()
    private let stateLock = NSLock()

    private weak var sink: NativeSurfaceSink?
    private var config: NativeSurfaceConfig?
    private var displayLink: CADisplayLink?
    private var pixelBufferPool: CVPixelBufferPool?
    private var poolWidth = 0
    private var poolHeight = 0

    private var surfaceId = ""
    private var isDirty = true
    private var isRendering = false
    private var lastFramePushTime: CFTimeInterval = 0
    private var lastRenderedBuffer: CVPixelBuffer?
    private var pinchBaseZoom: Double?

    public func start(config: NativeSurfaceConfig, sink: NativeSurfaceSink) throws {
        stateLock.lock()
        self.config = config
        self.sink = sink
        self.surfaceId = config.surfaceId
        self.isDirty = true
        self.lastFramePushTime = 0
        self.lastRenderedBuffer = nil
        stateLock.unlock()

        NativeChartsStore.shared.attach(surfaceId: config.surfaceId, producer: self, options: config.options)
        try setupPixelBufferPool(width: config.width, height: config.codedHeight)
        startDisplayLink(fps: config.fps)
    }

    public func stop() {
        DispatchQueue.main.async { [weak self] in
            self?.displayLink?.invalidate()
            self?.displayLink = nil
        }

        stateLock.lock()
        let activeId = surfaceId
        self.sink = nil
        self.config = nil
        stateLock.unlock()

        if !activeId.isEmpty {
            NativeChartsStore.shared.detach(surfaceId: activeId, producer: self)
        }

        renderQueue.sync {
            self.pixelBufferPool = nil
            self.lastRenderedBuffer = nil
            self.poolWidth = 0
            self.poolHeight = 0
        }
    }

    public func resize(width: Int, height: Int) {
        renderQueue.async { [weak self] in
            guard let self = self else { return }
            self.stateLock.lock()
            guard let prev = self.config else {
                self.stateLock.unlock()
                return
            }
            let updated = NativeSurfaceConfig(
                surfaceId: prev.surfaceId,
                width: width,
                height: height,
                fps: prev.fps,
                bitrate: prev.bitrate,
                stackedAlpha: prev.stackedAlpha,
                options: prev.options
            )
            self.config = updated
            self.isDirty = true
            self.stateLock.unlock()

            try? self.setupPixelBufferPool(width: updated.width, height: updated.codedHeight)
            self.lastRenderedBuffer = nil
        }
    }

    public func markChartDirty() {
        stateLock.lock()
        isDirty = true
        stateLock.unlock()
    }

    public func handleInput(_ event: SurfaceInputEvent) {
        stateLock.lock()
        let activeId = surfaceId
        stateLock.unlock()
        guard !activeId.isEmpty else { return }

        switch event.type {
        case .pointerDown:
            pinchBaseZoom = nil
            NativeChartsStore.shared.updateScrub(
                surfaceId: activeId,
                active: true,
                normX: Double(event.x),
                normY: Double(event.y)
            )
        case .pointerMove:
            NativeChartsStore.shared.updateScrub(
                surfaceId: activeId,
                active: true,
                normX: Double(event.x),
                normY: Double(event.y)
            )
        case .pointerUp, .pointerCancel:
            pinchBaseZoom = nil
            NativeChartsStore.shared.updateScrub(
                surfaceId: activeId,
                active: false,
                normX: Double(event.x),
                normY: Double(event.y)
            )
        case .pinch:
            let baseZoom = pinchBaseZoom ?? NativeChartsStore.shared.currentZoom(surfaceId: activeId)
            pinchBaseZoom = baseZoom
            NativeChartsStore.shared.applyPinch(
                surfaceId: activeId,
                baseZoom: baseZoom,
                scale: Double(event.param1)
            )
        default:
            break
        }
    }

    public func handleCommand(_ command: String, payload: [String: String]) -> [String: Any]? {
        stateLock.lock()
        let activeId = surfaceId
        stateLock.unlock()
        guard !activeId.isEmpty else { return nil }

        switch command {
        case "setChartType":
            let chartType = NativeChartType.parse(payload["chartType"])
            NativeChartsStore.shared.setChartType(surfaceId: activeId, chartType: chartType)
            return ["chartType": chartType.rawValue]
        case "setAppearance":
            let showGrid = payload["showGrid"].map { $0 != "false" && $0 != "0" }
            NativeChartsStore.shared.setAppearance(surfaceId: activeId, accentHex: payload["accentHex"], showGrid: showGrid)
            return ["ok": true]
        case "setViewport":
            let zoom = payload["zoom"].flatMap(Double.init)
            let panOffset = payload["panOffset"].flatMap(Double.init)
            NativeChartsStore.shared.setViewport(surfaceId: activeId, zoom: zoom, panOffset: panOffset)
            return ["ok": true]
        case "generateDemoData":
            let count = payload["count"].flatMap(Int.init) ?? 10_000
            let chartType = payload["chartType"].map { NativeChartType.parse($0) }
            let total = NativeChartsStore.shared.generateDemoData(surfaceId: activeId, count: count, chartType: chartType)
            return ["count": total]
        case "appendPoint":
            return handleAppendCommand(surfaceId: activeId, payload: payload)
        case "setSeries":
            return handleSetSeriesCommand(surfaceId: activeId, payload: payload)
        case "redraw", "refresh":
            markChartDirty()
            return ["ok": true]
        default:
            return nil
        }
    }

    private func handleAppendCommand(surfaceId: String, payload: [String: String]) -> [String: Any] {
        let value = payload["value"].flatMap(Double.init) ?? 0.0
        NativeChartsStore.shared.appendPoint(
            surfaceId: surfaceId,
            value: value,
            timestamp: payload["timestamp"].flatMap(Double.init),
            open: payload["open"].flatMap(Double.init),
            high: payload["high"].flatMap(Double.init),
            low: payload["low"].flatMap(Double.init),
            close: payload["close"].flatMap(Double.init)
        )
        return ["ok": true]
    }

    private func handleSetSeriesCommand(surfaceId: String, payload: [String: String]) -> [String: Any] {
        let chartType = NativeChartType.parse(payload["chartType"])
        let values = (payload["values"] ?? "")
            .split(separator: ",")
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        let points = values.map { NativeChartPoint(value: $0) }
        let showGrid = payload["showGrid"].map { $0 != "false" && $0 != "0" }
        NativeChartsStore.shared.setSeries(
            surfaceId: surfaceId,
            chartType: chartType,
            points: points,
            candles: nil,
            accentHex: payload["accentHex"],
            showGrid: showGrid
        )
        return ["count": points.count]
    }

    private func startDisplayLink(fps: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.displayLink?.invalidate()
            let link = CADisplayLink(target: self, selector: #selector(self.onDisplayLink(_:)))
            let target = Float(max(1, min(120, fps)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: min(30, target), maximum: target, preferred: target)
            link.add(to: .main, forMode: .common)
            self.displayLink = link
        }
    }

    @objc private func onDisplayLink(_ link: CADisplayLink) {
        renderQueue.async { [weak self] in
            self?.renderNextFrameIfNeeded()
        }
    }

    private func renderNextFrameIfNeeded() {
        guard !isRendering else { return }

        stateLock.lock()
        guard let activeConfig = config, let activeSink = sink else {
            stateLock.unlock()
            return
        }
        let dirtyNow = isDirty
        isDirty = false
        stateLock.unlock()

        let now = CACurrentMediaTime()
        if !dirtyNow {
            if let cached = lastRenderedBuffer, now - lastFramePushTime >= 0.75 {
                lastFramePushTime = now
                activeSink.pushPixelBuffer(cached, presentationTimeMs: now * 1000.0)
            }
            return
        }

        guard let buffer = allocatePixelBuffer(width: activeConfig.width, height: activeConfig.codedHeight) else {
            return
        }

        isRendering = true
        let snapshot = NativeChartsStore.shared.snapshot(for: activeConfig.surfaceId)
        renderer.render(
            snapshot: snapshot,
            into: buffer,
            width: activeConfig.width,
            height: activeConfig.height,
            stackedAlpha: activeConfig.stackedAlpha
        )
        isRendering = false

        lastRenderedBuffer = buffer
        lastFramePushTime = now
        activeSink.pushPixelBuffer(buffer, presentationTimeMs: now * 1000.0)
    }

    private func setupPixelBufferPool(width: Int, height: Int) throws {
        let attrs: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: width,
            kCVPixelBufferHeightKey: height,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        var pool: CVPixelBufferPool?
        let status = CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &pool)
        guard status == kCVReturnSuccess, let createdPool = pool else {
            throw NSError(
                domain: "CapgoNativeCharts.Producer",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Failed to allocate CVPixelBufferPool"]
            )
        }
        pixelBufferPool = createdPool
        poolWidth = width
        poolHeight = height
    }

    private func allocatePixelBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        if pixelBufferPool == nil || poolWidth != width || poolHeight != height {
            try? setupPixelBufferPool(width: width, height: height)
        }
        guard let pool = pixelBufferPool else { return nil }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer) == kCVReturnSuccess else {
            return nil
        }
        return buffer
    }
}
