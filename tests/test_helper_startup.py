"""Every operation resolves, and a request starts without the code of features it does not use."""
from importlib import import_module
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HELPER = Path(__file__).resolve().parents[1] / "helper"
sys.path.insert(0, str(HELPER))
from main import OPERATIONS


class HelperStartup(unittest.TestCase):
    def loaded(self, request):
        code = ("import io,sys,json; sys.path.insert(0, sys.argv[1]); sys.stdin = io.StringIO(sys.argv[2]); import main\n"
                "code = main.main(); print(json.dumps([code, sorted(sys.modules)]))")
        result = subprocess.run([sys.executable, "-c", code, str(HELPER), json.dumps(request)], capture_output=True, text=True,
                                env={**os.environ, "XDG_STATE_HOME": self.state.name}, check=True)
        status, modules = json.loads(result.stdout.splitlines()[-1])
        self.assertEqual(status, 0, result.stderr)
        return set(modules)

    def setUp(self):
        self.state = tempfile.TemporaryDirectory()
        self.addCleanup(self.state.cleanup)

    def test_every_operation_has_its_function(self):
        for operation, (module, function) in OPERATIONS.items():
            self.assertTrue(callable(getattr(import_module(module), function, None)), operation)

    def test_only_a_new_or_old_archive_loads_the_upgrade(self):
        self.assertIn("migrations", self.loaded({"operation": "status"}))
        self.assertNotIn("migrations", self.loaded({"operation": "status"}))

    def test_overview_leaves_recorders_and_transfer_unloaded(self):
        day = {"today": "2026-12-22", "anchor": "2026-12-22", "kind": "day", "first_day": 1}
        self.loaded({"operation": "status"})
        modules = self.loaded({"operation": "overview_query", **day})
        self.assertFalse(modules & {"transfer", "network_linux", "screen_activity", "dataclasses", "migrations"})


if __name__ == "__main__":
    unittest.main()
