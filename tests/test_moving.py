"""Archives that move between computers: every computer's screen time counts once, whatever the order of the moves.

Each test computer has its own archive and its own DMS, which reports a running total per day for 92 days.
Uses isolated temporary folders only.
"""

import copy
import datetime as dt
import json
from pathlib import Path
import random
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
import computers
from overview_reports import query as overview
from store import connect, ingest
from transfer import backup, clear_archive, restore

FIRST = dt.date(2026, 11, 1)


def date(day):
    return str(FIRST + dt.timedelta(days=day))


class Computer:
    def __init__(self, folder, name):
        self.db = connect(Path(folder) / name / "archive.sqlite3")
        self.dms = {}

    def use(self, day, **apps):
        counters = self.dms.setdefault(date(day), {})
        for app, seconds in apps.items():
            counters[app] = counters.get(app, 0) + seconds

    def report(self, today, days=92):
        """What the daemon imports after a start or a restore: DMS's whole history, with zeros for unused days."""
        end = FIRST + dt.timedelta(days=today)
        dates = [str(end - dt.timedelta(days=back)) for back in range(days - 1, -1, -1)]
        return ingest(self.db, {"today": str(end), "days": [
            {"date": item, "active": sum(self.dms.get(item, {}).values()), "apps": dict(self.dms.get(item, {}))} for item in dates]})

    def totals(self):
        return dict(self.db.execute("SELECT date,active FROM days WHERE active>0"))

    def app_totals(self):
        return {(day, app): seconds for day, app, seconds in self.db.execute("SELECT date,raw_id,seconds FROM daily_apps")}


class MovingTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.pc, self.laptop, self.desk = (Computer(self.folder.name, name) for name in ("pc", "laptop", "desk"))
        for day, seconds in enumerate((5000, 6000, 4000)):
            self.pc.use(day, browser=seconds, editor=day * 100 + 7)
        self.pc.report(2)

    def tearDown(self):
        for computer in (self.pc, self.laptop, self.desk):
            computer.db.close()
        self.folder.cleanup()

    def move(self, start, end, edit=None):
        path = Path(self.folder.name) / "moved.json"
        backup(start.db, {"path": str(path)})
        if edit:
            data = json.loads(path.read_text())
            edit(data)
            path.write_text(json.dumps(data))
        return restore(end.db, {"path": str(path)})

    def test_a_day_both_computers_were_used_adds_up_whoever_was_used_longer(self):
        for seconds in (60, 9000):
            with self.subTest(seconds=seconds):
                self.laptop.dms = {}
                self.laptop.use(2, browser=seconds)
                self.move(self.pc, self.laptop)
                self.laptop.report(2)
                self.assertEqual(self.laptop.totals(), {date(0): 5007, date(1): 6107, date(2): 4207 + seconds})
                self.assertEqual(self.laptop.app_totals()[date(2), "browser"], 4000 + seconds)

    def test_the_new_computer_keeps_counting_from_there(self):
        self.move(self.pc, self.laptop)
        self.laptop.use(2, player=100)
        self.laptop.report(2)
        self.laptop.use(2, player=50)
        self.laptop.report(2, days=1)
        self.laptop.use(3, player=30)
        self.laptop.report(3, days=1)
        self.assertEqual(self.laptop.totals(), {date(0): 5007, date(1): 6107, date(2): 4357, date(3): 30})

    def test_going_back_counts_no_day_twice(self):
        self.move(self.pc, self.laptop)
        self.laptop.use(2, editor=3600)
        self.laptop.use(3, editor=7200)
        self.laptop.report(3)
        # The first computer was used a little more after the move.
        self.pc.use(2, browser=500)
        self.pc.use(3, browser=10)
        self.move(self.laptop, self.pc)
        self.pc.report(4)
        expected = {date(0): 5007, date(1): 6107, date(2): 4707 + 3600, date(3): 7210}
        self.assertEqual(self.pc.totals(), expected)
        self.assertEqual(self.pc.app_totals()[date(2), "editor"], 207 + 3600)
        self.pc.use(4, browser=80)
        self.pc.report(4)
        self.assertEqual(self.pc.totals(), {**expected, date(4): 80})

    def test_restoring_on_the_same_computer_changes_nothing(self):
        before = self.pc.totals()
        self.pc.use(2, browser=300)
        self.move(self.pc, self.pc)
        self.pc.report(2)
        self.assertEqual(self.pc.totals(), {**before, date(2): before[date(2)] + 300})
        self.pc.use(3, browser=20)
        self.move(self.pc, self.pc)
        self.pc.report(3)
        self.assertEqual(self.pc.totals()[date(3)], 20)

    def test_a_finished_day_that_changed_does_not_make_it_another_computer(self):
        self.move(self.pc, self.pc)
        # DMS counted a last minute of a day after the backup was written.
        self.pc.use(1, browser=60)
        self.pc.report(2)
        self.assertEqual(self.pc.totals(), {date(0): 5007, date(1): 6167, date(2): 4207})

    def test_a_dms_that_was_reset_starts_a_new_count(self):
        self.pc.dms = {}
        self.pc.use(2, browser=45)
        self.move(self.pc, self.pc)
        self.pc.report(2)
        self.assertEqual(self.pc.totals(), {date(0): 5007, date(1): 6107, date(2): 4207 + 45})

    def test_coming_back_after_a_move_made_by_an_older_version(self):
        """Older versions wrote no list of computers; the days are still recognised as this computer's own."""
        def older(data):
            data.pop("computers", None)
        self.move(self.pc, self.laptop, older)
        self.laptop.use(2, editor=900)
        self.laptop.use(3, editor=1000)
        self.laptop.report(3)
        self.move(self.laptop, self.pc, older)
        self.pc.use(4, browser=5)
        self.pc.report(4)
        self.assertEqual(self.pc.totals(), {date(0): 5007, date(1): 6107, date(2): 4207 + 900, date(3): 1000, date(4): 5})

    def test_random_moves_between_three_computers_match_a_plain_model(self):
        """Truth: a day is the sum of each computer's last total that this line of archives has heard of."""
        for seed in range(25):
            with self.subTest(seed=seed), tempfile.TemporaryDirectory() as folder:
                chance = random.Random(seed)
                machines = [Computer(folder, str(index)) for index in range(3)]
                known = [{} for _ in machines]
                for machine in machines:
                    for day in range(4):
                        machine.use(day, **{chance.choice("abcd"): chance.randrange(200, 9000)})
                today, place = 4, 0

                def report():
                    machines[place].report(today)
                    known[place][place] = copy.deepcopy(machines[place].dms)
                    expected = {}
                    for days in known[place].values():
                        for day, apps in days.items():
                            for app, seconds in apps.items():
                                expected[day, app] = expected.get((day, app), 0) + seconds
                    self.assertEqual({key: value for key, value in machines[place].app_totals().items() if value}, expected)
                report()
                for _ in range(14):
                    if chance.random() < 0.6:
                        for machine in machines:
                            if chance.random() < 0.7:
                                machine.use(today, **{chance.choice("abcd"): chance.randrange(1, 5000)})
                        today += chance.randrange(0, 2)
                    if chance.random() < 0.6:
                        target = chance.randrange(3)
                        self.move(machines[place], machines[target])
                        known[target] = copy.deepcopy(known[place])
                        place = target
                    report()
                for machine in machines:
                    machine.db.close()

    def test_totals_of_other_computers_are_checked_before_a_restore(self):
        self.move(self.pc, self.laptop)
        self.laptop.report(2)
        self.laptop.use(3, editor=10)
        self.laptop.report(3)
        before = self.pc.totals()

        def broken(change):
            def edit(data):
                change(data["computers"][0])
            return edit
        for name, change in {
            "more than the day holds": lambda row: row.__setitem__(2, 10**6),
            "more of an app than the day holds": lambda row: row.__setitem__(3, {"browser": 5007}),
            "a day that is not in the archive": lambda row: row.__setitem__(1, "2020-01-01"),
            "no computer": lambda row: row.__setitem__(0, "pc"),
        }.items():
            with self.subTest(name), self.assertRaises(ValueError):
                self.move(self.laptop, self.pc, broken(change))
            self.assertEqual(self.pc.totals(), before)

    def test_only_the_first_day_on_a_computer_offers_a_restore(self):
        """Agent logs can be older than the computer's own records, and must not hide the offer."""
        def starts(computer, today, **period):
            return overview(computer.db, {"today": date(today), "anchor": date(today), **period})["starts_today"]
        self.assertTrue(starts(self.laptop, 5))
        self.laptop.use(5, browser=60)
        self.laptop.report(5)
        with self.laptop.db as db:
            db.execute("""INSERT INTO ai_records(provider,kind,key,file_key,session_key,session_kind,rank,ts_ms,day,hour,derived)
                          VALUES ('claude','response','a','f','s','main','0',0,?,9,0)""", (date(1),))
        self.assertTrue(starts(self.laptop, 5))
        self.assertFalse(starts(self.laptop, 5, kind="week"))
        self.assertFalse(starts(self.laptop, 5, anchor=date(4)))
        self.assertFalse(starts(self.laptop, 6))
        self.assertFalse(starts(self.pc, 2))

    def test_deleting_everything_forgets_the_other_computers(self):
        self.move(self.pc, self.laptop)
        self.laptop.report(2)
        self.assertTrue(computers.backup_data(self.laptop.db))
        clear_archive(self.laptop.db, date(2))
        self.assertEqual(computers.backup_data(self.laptop.db), [])

    def test_an_archive_that_never_moved_has_no_trace_of_it(self):
        """The extra table appears with the first move only, so an older version can still open the archive."""
        self.assertIsNone(self.pc.db.execute("SELECT 1 FROM sqlite_master WHERE name='computer_days'").fetchone())
        self.assertEqual(computers.backup_data(self.pc.db), [])


if __name__ == "__main__":
    unittest.main()
