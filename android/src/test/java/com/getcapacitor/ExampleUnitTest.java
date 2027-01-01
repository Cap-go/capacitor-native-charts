package com.getcapacitor;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import app.capgo.nativecharts.ChartDataGenerator;
import app.capgo.nativecharts.ChartDecimator;
import app.capgo.nativecharts.ChartIndexWindow;
import app.capgo.nativecharts.ChartValueBounds;
import app.capgo.nativecharts.NativeChartPoint;
import app.capgo.nativecharts.NativeChartType;
import app.capgo.nativecharts.NativeCharts;
import app.capgo.nativecharts.NativeChartsStore;
import java.util.List;
import kotlin.Pair;
import org.junit.Test;

public class ExampleUnitTest {

    @Test
    public void pluginVersionFollowsCapacitorMajor() {
        NativeCharts charts = new NativeCharts();
        assertTrue(charts.getPluginVersion().startsWith("9."));
    }

    @Test
    public void demoDataAndDecimationWork() {
        NativeCharts charts = new NativeCharts();
        String surfaceId = "android-unit-test";
        int count = charts.generateDemoData(surfaceId, 1000, NativeChartType.CANDLESTICK);
        assertEquals(1000, count);

        charts.appendPoint(surfaceId, 180.25, 1700000000000L, 179.5, 181.0, 179.0, 180.25);
        charts.setViewport(surfaceId, 5.0, 0.8);

        assertEquals(1001, NativeChartsStore.INSTANCE.snapshot(surfaceId).getPoints().size());

        Pair<List<NativeChartPoint>, ?> generated = ChartDataGenerator.INSTANCE.generate(10000);
        ChartIndexWindow window = ChartDecimator.INSTANCE.visibleWindow(generated.getFirst().size(), 10.0, 1.0);
        assertEquals(1000, window.getCount());
        ChartValueBounds bounds = ChartDecimator.INSTANCE.scalarBounds(generated.getFirst(), window);
        assertTrue(bounds.getMaxValue() > bounds.getMinValue());
    }

    @Test
    public void visibleWindowHandlesSeriesShorterThanEightPoints() {
        for (int total = 2; total < 8; total++) {
            ChartIndexWindow window = ChartDecimator.INSTANCE.visibleWindow(total, 4.0, 0.5);
            assertEquals(0, window.getStartIndex());
            assertEquals(total, window.getEndIndex());
        }
    }
}
