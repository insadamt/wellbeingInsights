import QtQuick
import QtTest
import "../ui/v2_0_0_dev_12/UsageListLayout.js" as Layout

TestCase {
    name: "UsageCardLayout"
    function test_groups_fit() {
        for (const font of [12, 14, 18, 22]) {
            const width = font * 56;
            const c = Layout.cardDimensions(width, font, font * 0.8, font * 0.8);
            verify(!c.stacked);
            verify(c.identity > c.results);
            verify(c.share > 0);
            fuzzyCompare(c.identity + c.share + c.results + c.chevron + font * 0.8 * 3, c.inner, 0.01);
        }
    }
    function test_reflows_at_narrow_width_or_large_text() {
        verify(Layout.cardDimensions(350, 14, 12, 12).stacked);
        verify(!Layout.cardDimensions(620, 14, 12, 12).stacked);
        verify(Layout.cardDimensions(620, 22, 12, 12).stacked);
        compare(Layout.cardDimensions(5, 14, 12, 12).identity, 0);
    }
}
