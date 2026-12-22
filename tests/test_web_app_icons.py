"""Icons of web apps are saved, so they survive a removed app and move to another computer.

Why: DMS hands a plain icon file over as "image://icon//path/to/file.png". That form was refused, so web apps only had an
icon as long as they were installed. Depends on a temporary archive and folder.
"""

from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from icons import copy_icon
from main import execute
from store import connect, ingest

PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 40


class WebAppIcons(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.db = connect(self.folder / "archive.sqlite3")
        self.addCleanup(self.db.close)
        self.file = self.folder / "you tube.png"
        self.file.write_bytes(PNG)

    def test_every_form_of_a_file_is_saved_and_a_themed_name_is_not(self):
        for value in (str(self.file), self.file.as_uri(), f"image://icon/{self.file}", f"image://icon/{self.file}?fallback=apps"):
            self.assertTrue(copy_icon(self.db, value).endswith(".png"), value)
        for value in ("", None, "image://icon/firefox", "image://other/" + str(self.file), "https://example.com/a.png", f"image://icon/{self.folder}/missing.png"):
            self.assertEqual(copy_icon(self.db, value), "", value)

    def test_combined_apps_without_an_icon_get_the_first_one_found(self):
        ingest(self.db, {"today": "2026-12-22", "days": [{"date": "2026-12-22", "active": 60, "apps": {"web-a": 40, "web-b": 20}}]})
        apps = lambda: execute(self.db, {"operation": "query", "today": "2026-12-22", "kind": "day"})["apps"]
        ids = [app["id"] for app in apps()]
        preview = execute(self.db, {"operation": "merge_preview", "app_ids": ids, "today": "2026-12-22", "kind": "day"})
        execute(self.db, {"operation": "merge", "app_ids": ids, "name": "YouTube", "membership_signature": preview["membership_signature"], "confirm": True, "today": "2026-12-22"})
        self.assertEqual([app["icon"] for app in apps()], [""])
        entry = lambda raw, path: {"raw_id": raw, "name": "Other", "icon_path": f"image://icon/{path}"}
        execute(self.db, {"operation": "catalog_update", "enrich": False, "entries": [entry("web-a", self.file)]})
        first = apps()[0]
        self.assertTrue(first["icon"].startswith("file://"))
        self.assertEqual(first["name"], "YouTube", "the chosen name stays")
        second = self.folder / "second.png"
        second.write_bytes(PNG + b"1")
        execute(self.db, {"operation": "catalog_update", "enrich": False, "entries": [entry("web-b", second)]})
        self.assertEqual(apps()[0]["icon"], first["icon"], "an icon that is there is never replaced")


if __name__ == "__main__":
    unittest.main()
