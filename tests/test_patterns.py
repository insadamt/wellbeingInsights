"""Check the previous-period values, rhythms, calendars and the cross-source overview; uses temporary archives only."""

import datetime as dt
import unittest

from test_pacing import Archive
from patterns import aligned, bucket_keys, resolution, rhythm
from store import ingest

DATE = dt.date.fromisoformat


class Alignment(unittest.TestCase):
    def test_every_period_has_one_readable_resolution(self):
        cases = {"hour": ("day", "2026-12-09", "2026-12-09"), "month": ("year", "2026-01-01", "2026-12-31"),
                 "date": ("custom", "2026-01-01", "2026-04-02"), "year": ("all", "2010-01-01", "2026-12-31")}
        for expected, (kind, start, end) in cases.items():
            self.assertEqual(resolution(kind, DATE(start), DATE(end)), expected)
        self.assertEqual(resolution("custom", DATE("2026-01-01"), DATE("2026-04-03")), "month", "a quarter is the longest daily chart")

    def test_buckets_cover_the_period_including_empty_ones(self):
        self.assertEqual([key for key, *_ in bucket_keys("hour", DATE("2026-12-09"), DATE("2026-12-09"))], list(range(24)))
        months = bucket_keys("month", DATE("2025-11-15"), DATE("2026-01-10"))
        self.assertEqual([key for key, *_ in months], ["2025-11", "2025-12", "2026-01"])
        self.assertEqual(months[1][1:], (DATE("2025-12-01"), DATE("2025-12-31")))
        self.assertEqual([key for key, *_ in bucket_keys("year", DATE("2024-06-01"), DATE("2026-01-01"))], ["2024", "2025", "2026"])

    def test_previous_values_never_shift_the_current_axis(self):
        self.assertEqual(aligned([1, 2, 3], 2), [1, 2])
        self.assertEqual(aligned([1], 3), [1, None, None])


class Rhythm(Archive):
    def test_counts_calendar_days_behind_each_weekday(self):
        self.db.executemany("INSERT INTO network_hours VALUES(?,?,?,?,1000,0,0)",
                            (("2026-11-15", 8, 5, 5), ("2026-11-16", 9, 1, 0), ("2026-11-23", 9, 2, 0)))
        # Sunday 15 November to Monday 23 November: two Sundays, two Mondays, one of every other day.
        found = rhythm(self.db, "network_hours", "SUM(rx+tx)", "1", (), ("2026-11-15", "2026-11-23"), "day")
        self.assertEqual(found["days"], [2, 2, 1, 1, 1, 1, 1])
        self.assertEqual((found["grid"][0][8], found["grid"][1][9]), (10, 3))
        self.assertIsNone(found["grid"][1][8], "an hour without records is not a measured zero")
        self.assertIsNone(rhythm(self.db, "network_hours", "SUM(rx)", "1", (), None, "day"))


class Everything(Archive):
    """One archive holding all five sources, so the overview can be compared with each page."""
    LEASE, KEYBOARD, MOUSE = "a" * 32, "b" * 64, "d" * 64

    def setUp(self):
        super().setUp()
        ingest(self.db, {"today": self.TODAY, "days": [
            {"date": "2026-10-31", "active": 10, "apps": {"editor": 10}},
            {"date": "2026-11-17", "active": 50, "apps": {"browser": 30, "editor": 20}},
            {"date": self.TODAY, "active": 60, "apps": {"browser": 45, "editor": 15}}]})
        self.request("device_observe", session=self.LEASE, sequence=1, observed_at=self.TODAY + "T08:00:00+00:00", connections=[
            {"id": "e" * 32, "name": "Keys", "kind": "keyboard", "transport": "usb", "sources": [self.KEYBOARD], "previous": [], "pointing_sources": []},
            {"id": "f" * 32, "name": "Mouse", "kind": "mouse", "transport": "usb", "sources": [], "previous": [], "pointing_sources": [self.MOUSE]}])
        for hardware, name in (("e" * 32, "Keys"), ("f" * 32, "Mouse")):
            self.request("device_add", session=self.LEASE, hardware=hardware, name=name)
        self.request("keyboard_begin", session=self.LEASE)
        hour = {"utc_offset": 0, "buttons": {"272": 3}, "doubles": 0, "counts": 10.0, "distance_observed": True, "contact_mm": 0,
                "scroll": [0, 0, 0, 0], "scroll_axes": [True, False], "active_ms": 1000, "sessions": {"1": 1000}}
        pointing = [{"id": self.MOUSE, "name": "Mouse", "kind": "mouse", "hours": [
            dict(hour, date=self.TODAY, hour=9), dict(hour, date="2026-11-17", hour=22, buttons={"272": 9})]}]
        self.request("keyboard_record", session=self.LEASE, sequence=1, pointing=pointing, devices=[
            {"id": self.KEYBOARD, "name": "Keys", "hours": [
                {"date": day, "hour": hour, "utc_offset": 0, "counts": {"30": count}}
                for day, hour, count in (("2026-11-17", 9, 4), ("2026-11-17", 20, 7), (self.TODAY, 9, 6))]}])
        self.db.executemany("INSERT INTO network_hours VALUES(?,?,?,?,1000,0,0)",
                            (("2026-11-17", 9, 100, 10), ("2026-11-17", 21, 900, 90), (self.TODAY, 9, 150, 50)))
        self.db.executemany("""INSERT INTO ai_records(provider,kind,key,file_key,session_key,session_kind,scope,rank,ts_ms,day,hour,
            model,client,effort,input,cache_read,cache_write,output,reasoning,derived)
            VALUES('codex','response',?,'f','s','main','','',0,?,?,?,'',NULL,?,0,0,0,NULL,0)""",
            (("r1", "2026-11-17", 9, "small", 10), ("r2", "2026-11-17", 23, "small", 500), ("r3", self.TODAY, 9, "large", 25)))
        self.db.commit()

    def overview(self, **request):
        report = self.request("overview_query", now_hour=10, **request)
        return report, {track["id"]: track for track in report["tracks"]}

    def test_today_shows_yesterday_whole_behind_a_comparison_cut_at_now(self):
        report, tracks = self.overview()
        self.assertEqual((report["unit"], len(report["labels"]), report["now_hour"]), ("hour", 24, 10))
        keyboard = tracks["keyboard"]
        self.assertEqual((keyboard["total"], keyboard["previous"], keyboard["delta"]["percent"]), (6, 4, 50.0))
        self.assertEqual((keyboard["ghost"][9], keyboard["ghost"][20]), (4, 7), "the evening of yesterday is visible but not compared")
        self.assertEqual((tracks["network"]["values"][9], tracks["network"]["ghost"][21]), (200, 990))
        self.assertEqual((tracks["ai"]["total"], tracks["ai"]["previous"], tracks["ai"]["ghost"][23]), (25, 10, 500))
        self.assertEqual(tracks["screen"]["basis"]["mode"], "full_partial", "daily screen time cannot be cut at the current hour")
        self.assertEqual(report["models"], [{"provider": "codex", "model": "large", "tokens": 25}])
        self.assertEqual([app["seconds"] for app in report["apps"]], [45, 15])

    def test_every_figure_equals_the_page_it_links_to(self):
        for kind in ("day", "week", "month", "year"):
            request = {"kind": kind, "anchor": self.TODAY, "first_day": 1, "now_hour": 10}
            _, tracks = self.overview(kind=kind, anchor=self.TODAY, first_day=1)
            network = self.request("network_query", include_live=False, **request)
            pages = {"screen": self.request("query", **request)["current"]["total"],
                     "keyboard": self.request("keyboard_query", registered_only=True, **request)["current"]["total"],
                     "pointing": self.request("pointing_query", **request)["metrics"]["clicks"],
                     "network": network["current"]["rx"] + network["current"]["tx"],
                     "ai": self.request("ai_query", **request)["current"]["tokens"]["total"]}
            self.assertNotIn(None, pages.values(), "every source must hold data for this comparison to mean anything")
            self.assertEqual({key: track["total"] for key, track in tracks.items()}, pages, kind)
            for track in tracks.values():
                self.assertEqual(len(track["values"]), len(track["ghost"]), (kind, track["id"]))
            if kind != "day":
                self.assertEqual({key: sum(value or 0 for value in track["values"]) for key, track in tracks.items()}, pages, kind)

    def test_all_time_shares_one_axis_and_compares_nothing(self):
        report, tracks = self.overview(kind="all")
        self.assertEqual((report["current"]["start"], report["unit"], len(report["labels"])), ("2026-10-31", "date", 19))
        self.assertTrue(all(len(track["values"]) == 19 and track["delta"] is None and track["ghost"] == [] for track in tracks.values()))

    def test_unrecorded_sources_are_missing_not_zero(self):
        _, tracks = self.overview(anchor="2026-10-31")
        self.assertEqual(tracks["screen"]["total"], 10)
        self.assertEqual([tracks[key]["total"] for key in ("keyboard", "pointing", "network")], [None, None, None])
        self.assertFalse(tracks["keyboard"]["recorded"])

    def test_months_of_different_length_keep_their_days(self):
        report = self.request("keyboard_query", kind="month", registered_only=True)
        self.assertEqual((len(report["timeline"]), len(report["ghost"])), (30, 30), "October's 31st day has no November bar")
        self.assertEqual(report["rhythm"]["grid"][2][20], 7)
        year = self.request("ai_query", kind="year")
        self.assertEqual((len(year["chart"]), year["chart"][10]["tokens"], len(year["calendar"])), (12, 535, 365))
        self.assertEqual(year["calendar"][DATE(self.TODAY).timetuple().tm_yday - 1], 25)

    def test_app_reports_carry_recent_days_and_rank(self):
        report = self.request("app_query", app_id="editor")
        self.assertEqual((len(report["recent"]), report["recent"][-1]["seconds"], report["recent"][-2]["seconds"]), (30, 15, 20))
        self.assertEqual(report["rank"], {"position": 2, "of": 2})
        self.assertNotIn("hours", report, "hourly screen focus is not measured per app")
        self.assertIsNone(self.request("app_query", app_id="editor", anchor="2026-11-01")["rank"])


if __name__ == "__main__":
    unittest.main()
