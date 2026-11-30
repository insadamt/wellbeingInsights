"""Measures isolated SQLite keyboard ingestion and reports, using generated hourly aggregates."""

import datetime as dt
import json
from pathlib import Path
import resource
import statistics
import tempfile
import time

from test_archive import connect, execute


def main():
    start = dt.date(2026, 3, 1)
    days = 92
    today = (start + dt.timedelta(days=days - 1)).isoformat()
    session = "a" * 32
    with tempfile.TemporaryDirectory(prefix="digital-activity-benchmark-") as folder:
        archive = Path(folder) / "archive.sqlite3"
        db = connect(archive)
        baseline_bytes = archive.stat().st_size
        execute(db, {"operation": "keyboard_begin", "session": session})
        elapsed = []
        started = time.process_time()
        sequence = 0
        for day in range(days):
            date = (start + dt.timedelta(days=day)).isoformat()
            for block in range(0, 24, 8):
                sequence += 1
                hours = [{"date": date, "hour": hour, "utc_offset": 0,
                          "counts": {str(code): 20 for code in range(2, 42)}}
                         for hour in range(block, block + 8)]
                devices = [{"id": str(device) * 64, "name": f"Keyboard {device}", "hours": hours}
                           for device in range(1, 4)]
                before = time.perf_counter()
                execute(db, {"operation": "keyboard_record", "session": session,
                             "sequence": sequence, "devices": devices})
                elapsed.append((time.perf_counter() - before) * 1000)
        ingest_cpu = time.process_time() - started
        report_ms = {}
        for kind, device in (("day", ""), ("week", "1" * 64), ("all", "")):
            results = []
            for _ in range(20):
                before = time.perf_counter()
                result = execute(db, {"operation": "keyboard_query", "kind": kind, "device": device, "today": today})
                results.append((time.perf_counter() - before) * 1000)
                assert result["current"]["total"] > 0
            report_ms[kind] = round(statistics.median(results), 2)
        counters = db.execute("SELECT COUNT(*) FROM keyboard_counts").fetchone()[0]
        db.close()
        print(json.dumps({"batches": sequence, "hourly_counter_rows": counters, "ingest_cpu_s": round(ingest_cpu, 3),
                          "batch_median_ms": round(statistics.median(elapsed), 2), "report_median_ms": report_ms,
                          "archive_growth_bytes": archive.stat().st_size - baseline_bytes,
                          "max_rss_kib": resource.getrusage(resource.RUSAGE_SELF).ru_maxrss}, indent=2))


if __name__ == "__main__":
    main()
