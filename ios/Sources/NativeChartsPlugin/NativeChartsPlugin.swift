import Capacitor
import Foundation

#if canImport(CapgoNativeSurfaceCore)
import CapgoNativeSurfaceCore
#elseif canImport(CapgoCapacitorNativeSurface)
import CapgoCapacitorNativeSurface
#endif
#if canImport(CapacitorNativeSurfacePlugin)
import CapacitorNativeSurfacePlugin
#endif

@objc(NativeChartsPlugin)
public class NativeChartsPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "NativeChartsPlugin"
    public let jsName = "NativeCharts"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "getPluginVersion", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setSeries", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "appendPoint", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setViewport", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "generateDemoData", returnType: CAPPluginReturnPromise)
    ]

    private let implementation = NativeCharts()

    override public func load() {
        super.load()
        // Apps never install Native Surface: register its bridge when the app does not list it.
        CapacitorNativeSurfacePlugin.ensureRegistered(on: bridge)
        NativeSurfaceRegistry.shared.registerProducer(type: "native-charts") {
            NativeChartsProducer()
        }
    }

    @objc func getPluginVersion(_ call: CAPPluginCall) {
        call.resolve([
            "version": implementation.getPluginVersion()
        ])
    }

    @objc func setSeries(_ call: CAPPluginCall) {
        guard let surfaceId = call.getString("surfaceId"), !surfaceId.isEmpty else {
            call.reject("surfaceId is required")
            return
        }
        let chartType = NativeChartType.parse(call.getString("chartType"))
        let accentHex = call.getString("accentHex")
        let showGrid = call.getBool("showGrid")

        let rawPoints = call.getArray("points", JSObject.self) ?? []
        let points = parsePoints(rawPoints)
        let rawCandles = call.getArray("candles", JSObject.self)
        let candles = rawCandles.map { parseCandles($0) }

        implementation.setSeries(
            surfaceId: surfaceId,
            chartType: chartType,
            points: points,
            candles: candles,
            accentHex: accentHex,
            showGrid: showGrid
        )
        call.resolve()
    }

    @objc func appendPoint(_ call: CAPPluginCall) {
        guard let surfaceId = call.getString("surfaceId"), !surfaceId.isEmpty else {
            call.reject("surfaceId is required")
            return
        }
        guard let value = call.getDouble("value") else {
            call.reject("value is required")
            return
        }
        implementation.appendPoint(
            surfaceId: surfaceId,
            value: value,
            timestamp: call.getDouble("timestamp"),
            open: call.getDouble("open"),
            high: call.getDouble("high"),
            low: call.getDouble("low"),
            close: call.getDouble("close")
        )
        call.resolve()
    }

    @objc func setViewport(_ call: CAPPluginCall) {
        guard let surfaceId = call.getString("surfaceId"), !surfaceId.isEmpty else {
            call.reject("surfaceId is required")
            return
        }
        implementation.setViewport(
            surfaceId: surfaceId,
            zoom: call.getDouble("zoom"),
            panOffset: call.getDouble("panOffset")
        )
        call.resolve()
    }

    @objc func generateDemoData(_ call: CAPPluginCall) {
        guard let surfaceId = call.getString("surfaceId"), !surfaceId.isEmpty else {
            call.reject("surfaceId is required")
            return
        }
        let count = call.getInt("count") ?? 10_000
        let chartType = call.getString("chartType").map { NativeChartType.parse($0) }
        let total = implementation.generateDemoData(
            surfaceId: surfaceId,
            count: count,
            chartType: chartType
        )
        call.resolve([
            "count": total
        ])
    }

    private func parsePoints(_ rawList: [JSObject]) -> [NativeChartPoint] {
        var output: [NativeChartPoint] = []
        output.reserveCapacity(rawList.count)
        for item in rawList {
            if let numeric = extractDouble(item["value"]) ?? extractDouble(item["y"]) {
                let timestamp = extractDouble(item["timestamp"]) ?? 0.0
                let label = item["label"] as? String
                output.append(NativeChartPoint(value: numeric, timestamp: timestamp, label: label))
            }
        }
        return output
    }

    private func parseCandles(_ rawList: [JSObject]) -> [NativeCandlePoint] {
        var output: [NativeCandlePoint] = []
        output.reserveCapacity(rawList.count)
        for item in rawList {
            guard let openVal = extractDouble(item["open"]),
                  let highVal = extractDouble(item["high"]),
                  let lowVal = extractDouble(item["low"]),
                  let closeVal = extractDouble(item["close"]) else {
                continue
            }
            let timestamp = extractDouble(item["timestamp"]) ?? 0.0
            let volume = extractDouble(item["volume"]) ?? 0.0
            output.append(
                NativeCandlePoint(
                    open: openVal,
                    high: highVal,
                    low: lowVal,
                    close: closeVal,
                    timestamp: timestamp,
                    volume: volume
                )
            )
        }
        return output
    }

    private func extractDouble(_ raw: JSValue?) -> Double? {
        if let val = raw as? Double { return val }
        if let val = raw as? Int { return Double(val) }
        if let val = raw as? NSNumber { return val.doubleValue }
        return nil
    }
}
