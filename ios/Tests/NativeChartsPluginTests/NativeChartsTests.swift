import XCTest
@testable import NativeChartsPlugin

class NativeChartsTests: XCTestCase {
    func testGetPluginVersion() {
        let implementation = NativeCharts()
        XCTAssertEqual("9.0.0", implementation.getPluginVersion())
    }

    func testGenerateDemoDataAndAppendPoint() {
        let implementation = NativeCharts()
        let surfaceId = "unit-test-chart"
        let generated = implementation.generateDemoData(surfaceId: surfaceId, count: 1_000, chartType: .candlestick)
        XCTAssertEqual(1_000, generated)

        implementation.appendPoint(
            surfaceId: surfaceId,
            value: 205.5,
            timestamp: 1_700_000_000_000,
            open: 204.0,
            high: 206.0,
            low: 203.5,
            close: 205.5
        )
        implementation.setViewport(surfaceId: surfaceId, zoom: 4.0, panOffset: 0.75)

        let snapshot = NativeChartsStore.shared.snapshot(for: surfaceId)
        XCTAssertEqual(.candlestick, snapshot.chartType)
        XCTAssertEqual(1_001, snapshot.points.count)
        XCTAssertEqual(1_001, snapshot.candles.count)
        XCTAssertEqual(4.0, snapshot.viewport.zoom, accuracy: 0.001)
        XCTAssertEqual(0.75, snapshot.viewport.panOffset, accuracy: 0.001)
    }

    func testDecimatorWindowAndBounds() {
        let generated = ChartDataGenerator.generate(count: 10_000)
        let window = ChartDecimator.visibleWindow(total: generated.0.count, zoom: 10.0, panOffset: 1.0)
        XCTAssertEqual(1_000, window.count)
        XCTAssertEqual(10_000, window.endIndex)

        let bounds = ChartDecimator.scalarBounds(points: generated.0, window: window)
        XCTAssertGreaterThan(bounds.maxValue, bounds.minValue)
    }
}
