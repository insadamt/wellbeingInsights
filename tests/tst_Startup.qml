// Today cache identity is local-date specific; no shell, archive, or graphics dependencies.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_12/TodayCache.js" as Cache

TestCase {
    name: "WellbeingStartup"
    function test_onlyTodayRequestsShareCache() {
        verify(Cache.isToday({kind:"day",anchor:"2026-11-16"}, "2026-11-16"));
        verify(Cache.isToday({kind:"day"}, "2026-11-16"));
        verify(!Cache.isToday({kind:"day",anchor:"2026-11-15"}, "2026-11-16"));
        verify(!Cache.isToday({kind:"week",anchor:"2026-11-16"}, "2026-11-16"));
    }
    function test_matchingSnapshotIsReusedByIdentity() {
        const report = {period:"day",current:{start:"2026-11-16",end:"2026-11-16",total:600}};
        compare(Cache.snapshot(report,"2026-11-16"),report);
    }
    function test_oldAndUnrelatedReportsAreRejected() {
        compare(Cache.snapshot({period:"day",current:{start:"2026-11-15",end:"2026-11-15"}},"2026-11-16"),null);
        compare(Cache.snapshot({period:"month",current:{start:"2026-11-01",end:"2026-11-30"}},"2026-11-16"),null);
        compare(Cache.snapshot(null,"2026-11-16"),null);
    }
    function test_zeroUsageIsStillAUsableSnapshot() {
        const report = {period:"day",current:{start:"2026-11-16",end:"2026-11-16",total:0,observed_days:0}};
        compare(Cache.snapshot(report,"2026-11-16"),report);
    }
}
