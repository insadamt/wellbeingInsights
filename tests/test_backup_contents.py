"""What a backup carries besides the records, what can be seen of it before a restore, and what it says when it cannot be used.

Uses isolated temporary folders only.
"""

import datetime as dt
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from catalog import app_info, merge_apps, undo_merge, update_metadata
from icons import asset_directory
from keyboard_store import begin, record
from main import execute
from overview_reports import query as overview
from running_total import running_totals
from store import connect, ingest, metadata
from transfer import BACKUP_VERSION, backup, restore

TODAY, YESTERDAY = "2026-11-15", "2026-11-14"
KEYBOARD, SESSION = "b" * 64, "a" * 32
TILES = {"widgets": [{"id": "topApps", "w": 2, "h": 4, "col": 2, "row": 0, "sort": "most"}], "panelRows": 4}


class BackupTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.root = Path(self.folder.name)
        self.old, self.new = connect(self.root / "old/archive.sqlite3"), connect(self.root / "new/archive.sqlite3")
        self.file = self.root / "backup.json"
        for date, minute, active in ((YESTERDAY, 600, 1200), (YESTERDAY, 1000, 3000), (TODAY, 500, 900)):
            ingest(self.old, {"today": date, "now_minute": minute, "days": [{"date": date, "active": active, "apps": {"editor": active}}]})
        begin(self.old, {"session": SESSION})
        record(self.old, {"session": SESSION, "sequence": 1, "devices": [{"id": KEYBOARD, "name": "Keys", "hours": [
            {"date": "2026-11-10", "hour": 9, "utc_offset": 0, "counts": {"30": 25}}]}]})

    def tearDown(self):
        self.old.close()
        self.new.close()
        self.folder.cleanup()

    def saved(self, edit=None, **fields):
        result = backup(self.old, {"path": str(self.file), **fields})
        if edit:
            data = json.loads(self.file.read_text())
            edit(data)
            self.file.write_text(json.dumps(data))
        return result

    def check(self, db=None):
        return execute(db or self.new, {"operation": "backup_check", "path": str(self.file), "today": TODAY, "request_token": "check"})

    # ===== Contents =====
    def test_settings_travel_and_unknown_ones_do_not(self):
        self.saved(settings={"metric": "switches", "interval": 5, "changes": "multiple", "compare": "whole", "tiles": TILES, "password": "secret"})
        self.assertNotIn("secret", self.file.read_text())
        result = restore(self.new, {"path": str(self.file)})
        self.assertEqual(result["settings"], {"metric": "switches", "interval": 5, "changes": "multiple", "compare": "whole", "tiles": TILES})

    def test_settings_that_make_no_sense_are_left_out(self):
        for wrong in ({"metric": "mood"}, {"changes": "roman"}, {"compare": "half"}, {"interval": 0}, {"interval": True}, {"tiles": []}, {"tiles": {"widgets": "x" * 20000}}, None, 7):
            with self.subTest(wrong=wrong):
                self.saved(lambda data: data.__setitem__("settings", wrong))
                self.assertEqual(restore(self.new, {"path": str(self.file)})["settings"], {})

    def test_the_course_of_the_last_days_travels(self):
        self.saved()
        restore(self.new, {"path": str(self.file)})
        self.assertEqual(running_totals(self.new, YESTERDAY), [[0, 0], [600, 1200], [1000, 3000], [1440, 3000]])
        for wrong in ({YESTERDAY: [[600, 1200], [500, 1300]]}, {YESTERDAY: [[600, "1200"]]}, {"yesterday": [[1, 1]]}, {YESTERDAY: 5}):
            with self.subTest(wrong=wrong), self.assertRaises(ValueError):
                self.saved(lambda data: data.__setitem__("running", wrong))
                restore(self.new, {"path": str(self.file)})

    def test_an_older_file_without_the_new_parts_still_restores(self):
        def older(data):
            for part in ("saved", "settings", "running", "computers"):
                data.pop(part)
        self.saved(older)
        self.assertIsNone(self.check()["saved"])
        self.assertEqual(restore(self.new, {"path": str(self.file)})["settings"], {})
        self.assertEqual(self.new.execute("SELECT SUM(active) FROM days").fetchone()[0], 3900)

    def test_the_archive_remembers_its_last_backup(self):
        self.assertIsNone(execute(self.old, {"operation": "status"})["last_backup"])
        saved = self.saved()["saved"]
        self.assertEqual(execute(self.old, {"operation": "status"})["last_backup"], saved)
        self.assertLess(abs(dt.datetime.fromisoformat(saved).timestamp() - dt.datetime.now().timestamp()), 60)
        # The file it was restored from is a backup of the new archive too; the automatic safety copy is not.
        restore(self.new, {"path": str(self.file)})
        self.assertEqual(metadata(self.new)["last_backup"], saved)

    # ===== A look before restoring =====
    def test_a_check_shows_both_sides_with_the_figures_of_the_overview(self):
        self.saved(settings={"metric": "openings"})
        ingest(self.new, {"today": TODAY, "days": [{"date": TODAY, "active": 60, "apps": {}}]})
        seen = self.check()
        self.assertEqual(seen["request_token"], "check")
        self.assertEqual(seen["version"], BACKUP_VERSION)
        self.assertEqual(seen["bytes"], self.file.stat().st_size)
        self.assertEqual((seen["settings"], seen["keeps_ai"]), (True, False))
        self.assertEqual(seen["backup"]["since"], "2026-11-10")
        self.assertEqual(seen["archive"], {"since": TODAY, "totals": {"screen": 60, "keyboard": None, "pointing": None, "network": None, "ai": None}})
        report = overview(self.old, {"kind": "all", "today": TODAY, "anchor": TODAY})
        self.assertEqual(seen["backup"]["totals"], {track["id"]: track["total"] for track in report["tracks"]})
        self.assertEqual(seen["backup"]["totals"]["screen"], 3900)

    def test_a_check_changes_nothing(self):
        self.saved()
        ingest(self.new, {"today": TODAY, "days": [{"date": TODAY, "active": 60, "apps": {}}]})
        before = list(self.new.iterdump())
        files = sorted(self.root.rglob("*"))
        self.check()
        self.assertEqual(list(self.new.iterdump()), before)
        self.assertEqual(sorted(self.root.rglob("*")), files)

    def test_a_check_says_when_a_file_has_no_ai_use(self):
        def older(data):
            data["version"] = 11
            data.pop("ai")
        self.saved(older)
        seen = self.check()
        self.assertTrue(seen["keeps_ai"])

    # ===== Files that cannot be used =====
    def test_every_unusable_file_says_why(self):
        self.saved()
        whole = self.file.read_text()

        def edited(**changes):
            return json.dumps({**json.loads(whole), **changes})
        for reason, content in {
            "not a Digital Activity backup": '{"format": "something else"}',
            "not a Digital Activity backup, or it was cut off": whole[:-200],
            "newer version": edited(version=BACKUP_VERSION + 1),
            "is damaged": edited(activity=[{"date": TODAY, "apps": {"nobody": {"openings": 1, "switches": 0}}}]),
            "damaged and": edited(keyboard={"keyboard_groups": []} | {name: [["x" * 3]] for name in json.loads(whole)["keyboard"] if name != "keyboard_groups"}),
            "damaged and cannot": edited(days=[["2026-11-15"]]),
            "damaged and cannot be restored": edited(network={**json.loads(whole)["network"], "network_groups": [{}]}),
        }.items():
            self.file.write_text(content)
            for operation in ("backup_check", "restore"):
                with self.subTest(reason=reason, operation=operation), self.assertRaises(ValueError) as caught:
                    execute(self.new, {"operation": operation, "path": str(self.file), "confirm": True, "today": TODAY})
                self.assertIn(reason, str(caught.exception))
        with self.assertRaisesRegex(ValueError, "could not be read"):
            execute(self.new, {"operation": "backup_check", "path": str(self.root / "gone.json"), "today": TODAY})
        self.assertEqual(self.new.execute("SELECT COUNT(*) FROM days").fetchone()[0], 0)

    def test_a_lost_icon_does_not_cost_the_history(self):
        picture = self.root / "editor.svg"
        picture.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16"/></svg>')
        ingest(self.old, {"today": TODAY, "days": [{"date": TODAY, "active": 900, "apps": {"editor": 800, "notes": 100}}]})
        update_metadata(self.old, {"enrich": False, "entries": [{"raw_id": "editor", "name": "Editor", "icon_path": str(picture)}]})
        merge_apps(self.old, {"app_ids": ["editor", "notes"], "confirm": True, "name": "Writing"})
        for item in asset_directory(self.old).iterdir():
            item.unlink()
        self.saved()
        restore(self.new, {"path": str(self.file)})
        self.assertEqual((app_info(self.new, "editor")["name"], app_info(self.new, "editor")["icon_hash"]), ("Writing", ""))
        undo_merge(self.new, {"confirm": True})
        self.assertEqual((app_info(self.new, "editor")["name"], app_info(self.new, "editor")["icon_hash"]), ("Editor", ""))

    # ===== The copies the app makes itself =====
    def test_older_safety_copies_can_be_deleted_and_the_newest_stays(self):
        folder = self.root / "new"
        older = ["before-schema-12-20261208T183957134024.sqlite3", "before-restore-20261201T090000000000.json"]
        kept = ["before-schema-14-20261209T113303335219.sqlite3", "before-schema-9-mine.sqlite3", "before-restore-20261201T090000000000.json.bak", "before-dev-35", "wellbeing.json"]
        for size, name in enumerate(older + kept, 1):
            (folder / name).write_bytes(b"x" * size)
        status = execute(self.new, {"operation": "status"})["copies"]
        self.assertEqual(status, {"count": 3, "bytes": 1 + 2 + 3, "older": 2, "older_bytes": 1 + 2})
        with self.assertRaisesRegex(ValueError, "confirmation"):
            execute(self.new, {"operation": "copies_delete"})
        self.assertEqual(execute(self.new, {"operation": "copies_delete", "confirm": True}), {"deleted": 2, "freed": 3})
        self.assertEqual(sorted(path.name for path in folder.iterdir()), sorted(["archive.sqlite3", *kept]))
        self.assertEqual(execute(self.new, {"operation": "copies_delete", "confirm": True})["deleted"], 0)

    def test_a_restore_can_be_undone_with_the_copy_it_made(self):
        self.saved()
        ingest(self.new, {"today": TODAY, "days": [{"date": TODAY, "active": 77, "apps": {"firefox": 77}}]})
        result = restore(self.new, {"path": str(self.file), "settings": {"interval": 10}})
        self.assertEqual(execute(self.new, {"operation": "status"})["copies"]["count"], 1)
        back = restore(self.new, {"path": result["recovery_backup"]})
        self.assertEqual(back["settings"], {"interval": 10})
        self.assertEqual([tuple(row) for row in self.new.execute("SELECT date,active FROM days")], [(TODAY, 77)])
        # DMS reports the same day again: it is still this computer's, so nothing doubles.
        ingest(self.new, {"today": TODAY, "days": [{"date": TODAY, "active": 80, "apps": {"firefox": 80}}]})
        self.assertEqual(self.new.execute("SELECT active FROM days").fetchone()[0], 80)

    # ===== Age of the archive =====
    def test_the_first_day_is_the_first_one_recorded_by_any_source(self):
        ingest(self.old, {"today": TODAY, "days": [{"date": "2026-09-01", "active": 0, "apps": {}}]})
        previous = os.environ.get("XDG_STATE_HOME")
        os.environ["XDG_STATE_HOME"] = self.folder.name
        try:
            self.assertEqual(execute(self.old, {"operation": "status"})["since"], "2026-11-10")
        finally:
            os.environ.pop("XDG_STATE_HOME") if previous is None else os.environ.update(XDG_STATE_HOME=previous)


if __name__ == "__main__":
    unittest.main()
