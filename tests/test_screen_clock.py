import datetime as dt
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from screen_client import Collector


class ScreenClockTest(unittest.TestCase):
    def test_sleep_and_clock_steps_rebase_calendar_buckets_without_counting_the_gap(self):
        panel = "65\t50616e656c\t\t\t\t0\t0\t100\t100\t100\t100\t100\t100\t60\t1\t0\t1"
        payload = "S\t1\t65\t45\t45\n" + panel
        for days in (1, -1):
            with self.subTest(days=days):
                collector = Collector()
                previous = dt.datetime(2026, 12, 3, 12)
                after = previous + dt.timedelta(days=days)
                collector.activity.wall_offset_ms = int(previous.timestamp() * 1000) - 10_000
                with patch("screen_client.emit"):
                    for seq, seconds, wall in (
                        (1, 10, previous),
                        (2, 11, previous + dt.timedelta(seconds=1)),
                        (3, 12, after),
                        (4, 13, after + dt.timedelta(seconds=1)),
                    ):
                        with (patch("screen_client.time.monotonic_ns", return_value=seconds * 10**9),
                              patch("screen_client.time.time_ns", return_value=int(wall.timestamp()) * 10**9)):
                            collector.packet(f"1\t{seq}\t{seconds * 10**6}\t{payload}".encode(), 7)
                self.assertEqual({key[1]: row["on_ms"] for key, row in collector.activity.hours.items()},
                                 {previous.date().isoformat(): 1000, after.date().isoformat(): 1000})
