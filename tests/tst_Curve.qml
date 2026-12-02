// Numeric regression checks for bounded interpolation and faithful calendar gaps; no rendering required.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_12/Curve.js" as Curve

TestCase {
    name: "WellbeingCurve"

    function test_monotoneInterpolationNeverInventsPeaks() {
        for (const values of [[0, 1, 100, 101], [100, 1, 0, 30], [0, 100, 0, 100], [5, 5, 5, 5], [0, 0, 100, 100]]) {
            const points = values.map((value, index) => ({x: index * 10, y: value}));
            for (const curve of Curve.cubics(points)) {
                for (let step = 0; step <= 100; step++) {
                    const value = Curve.valueAt(curve, step / 100);
                    verify(value >= Math.min(curve.start.y, curve.end.y) - 0.0001);
                    verify(value <= Math.max(curve.start.y, curve.end.y) + 0.0001);
                }
            }
        }
    }

    function test_unknownAndFutureDatesBreakLines() {
        const source = [
            {date: "2026-11-11", seconds: 100, observed_days: 1},
            {date: "2026-11-12", seconds: 0, observed_days: 0},
            {date: "2026-11-13", seconds: 200, observed_days: 1},
            {date: "2026-11-14", seconds: 0, observed_days: 1},
            {date: "2026-11-16", seconds: 300, observed_days: 1}
        ];
        const segments = Curve.segments(source, 100, 100, 400, 5, "2026-11-15");
        compare(segments.length, 2);
        compare(segments[0].length, 1);
        compare(segments[1].length, 2);
        compare(segments[1][1].index, 3);
        compare(segments[1][1].y, 95);
    }

    function test_singlePointAndCalendarSlots() {
        const one = Curve.segments([{date: "2026-11", seconds: 50, observed_days: 1}], 100, 100, 100, 5, "2026-11-15");
        compare(one[0][0].x, 50);
        compare(Curve.cubics(one[0]).length, 0);
        const months = Curve.segments([{date: "2026-10", seconds: 50, observed_days: 1}, {date: "2026-11", seconds: 60, observed_days: 1}], 100, 100, 100, 5, "2026-11-15");
        compare(months[0][0].x, 5);
        compare(months[0][1].x, 95);
        compare(Curve.segments([], 100, 100, 1, 5, "2026-11-15").length, 0);
    }

    function test_inspectionFollowsTheCurveContinuously() {
        const points = [{index: 0, x: 0, y: 100}, {index: 1, x: 50, y: 20}, {index: 2, x: 100, y: 80}];
        const groups = [points];
        const paths = [Curve.cubics(points)];
        const first = Curve.inspect(groups, 25, paths);
        const next = Curve.inspect(groups, 25.1, paths);
        compare(first.x, 25);
        compare(next.x, 25.1);
        fuzzyCompare(first.y, Curve.valueAt(paths[0][0], 0.5), 0.0001);
        verify(Math.abs(next.y - first.y) < 1);
        verify(first.y > 20 && first.y < 100);
    }

    function test_inspectionDoesNotInterpolateAcrossGaps() {
        const groups = [[{index: 0, x: 5, y: 50}], [{index: 2, x: 95, y: 10}]];
        const left = Curve.inspect(groups, 25);
        const right = Curve.inspect(groups, 75);
        compare(left.x, 5);
        compare(right.x, 95);
        verify(left.group !== right.group);
        compare(Curve.inspect([], 25), null);
    }

    function test_wheelInputPreservesVerticalPageScroll() {
        compare(Curve.wheelDirection(0, 120, 0, 0, false), "vertical");
        compare(Curve.wheelDirection(120, 0, 0, 0, false), "horizontal");
        compare(Curve.wheelDirection(0, 0, 0, -20, false), "vertical");
        compare(Curve.wheelDirection(0, 0, 25, 2, false), "horizontal");
        compare(Curve.wheelDirection(0, 120, 0, 0, true), "horizontal");
    }
}
