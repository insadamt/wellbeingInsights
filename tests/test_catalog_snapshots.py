"""Catalog, snapshot, migration, and backup regressions; all databases/assets are temporary."""
import datetime as dt
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "helper"))
from analytics import app_query, query, merge_preview, app_page
from catalog import app_info, update_metadata, merge_apps, undo_merge, suggestions, dismiss_suggestion, catalog_page, merged_groups
from icons import asset_directory
from main import execute
from snapshots import background_work
from store import connect, ingest
from transfer import backup, restore


class CatalogSnapshotTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.db = connect(self.root / "archive.sqlite3")
        self.selection = {"kind":"month", "anchor":"2024-02-01", "today":"2024-04-15"}
        self.seed("2024-02-01", {"native":100,"flatpak":200})
        self.seed("2024-02-02", {"native":300})
        self.seed("2024-03-01", {"flatpak":50})

    def tearDown(self):
        self.db.close()
        self.temp.cleanup()

    def seed(self, date, apps):
        return ingest(self.db, {"today":"2024-04-15", "days":[{"date":date,"active":sum(apps.values()),"apps":apps}]})

    def metadata(self, raw, **changes):
        return update_metadata(self.db, {"enrich":False,"entries":[{"raw_id":raw,"name":"Editor","component_id":"org.example.Editor",**changes}]})

    def test_metadata_preserved_and_suggestions_never_merge(self):
        self.metadata("native");self.metadata("flatpak")
        self.assertNotEqual(app_info(self.db,"native")["canonical_id"],app_info(self.db,"flatpak")["canonical_id"])
        self.assertEqual(len(suggestions(self.db,{})["suggestions"]),1)
        self.metadata("native",name="")
        self.assertEqual(app_info(self.db,"native")["name"],"Editor")
        dismiss_suggestion(self.db,{"app_ids":["native","flatpak"]})
        self.assertEqual(suggestions(self.db,{})["suggestions"],[])

    def test_unarchived_icon_fallback_follows_selected_merge_target(self):
        preview = merge_preview(self.db, {**self.selection, "app_ids": ["flatpak", "native"]})
        self.assertFalse(preview["apps"][1]["icon"])
        result = merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True,
                                      "membership_signature": preview["membership_signature"]})
        self.assertEqual(result["app"]["source_ids"][0], "native")
        self.assertEqual(app_info(self.db, "flatpak")["source_ids"][0], "native")
        undo_merge(self.db, {"confirm": True})
        self.assertEqual(app_info(self.db, "flatpak")["source_ids"], ["flatpak"])

    def test_edit_and_separate_individual_members_preserves_usage(self):
        self.seed("2024-02-03", {"third": 70})
        self.metadata("native", name="Native")
        self.metadata("flatpak", name="Flatpak")
        merge_apps(self.db, {"app_ids": ["native", "flatpak", "third"], "confirm": True, "name": "Tools"})
        group = merged_groups(self.db, {})["groups"][0]
        arguments = {"group_id": group["app"]["canonical_id"], "membership_signature": group["membership_signature"]}
        execute(self.db, {"operation": "update_group", **arguments, "name": "Work", "icon_hash": ""})
        self.assertEqual(app_info(self.db, "third")["name"], "Work")
        execute(self.db, {"operation": "remove_group_member", **arguments, "source_id": "native", "confirm": True})
        self.assertEqual(app_info(self.db, "native")["name"], "Native")
        self.assertEqual(app_info(self.db, "flatpak")["name"], "Work")
        self.assertEqual(app_info(self.db, "flatpak")["source_ids"], ["flatpak", "third"])
        self.assertEqual(app_query(self.db, {**self.selection, "app_id": "native"})["current"]["total"], 400)
        self.assertEqual(app_query(self.db, {**self.selection, "app_id": "flatpak"})["current"]["total"], 270)
        with self.assertRaises(ValueError):
            execute(self.db, {"operation": "remove_group_member", **arguments, "source_id": "flatpak", "confirm": True})
        self.assertEqual(query(self.db, self.selection)["current"]["total"], 670)

    def test_group_icon_upload_and_validation(self):
        merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True})
        group = merged_groups(self.db, {})["groups"][0]
        args = {"operation": "update_group", "group_id": group["app"]["canonical_id"], "membership_signature": group["membership_signature"], "name": "Tools"}
        icon = self.root / "icon.svg"
        icon.write_text('<svg xmlns="http://www.w3.org/2000/svg"/>')
        result = execute(self.db, {**args, "icon_path": str(icon)})
        self.assertTrue(result["app"]["icon_hash"].endswith(".svg"))
        icon.write_text('<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>')
        with self.assertRaises(ValueError):
            execute(self.db, {**args, "icon_path": str(icon)})
        path = self.root / "group-backup.json"
        backup(self.db, {"path": str(path)})
        execute(self.db, {"operation": "clear", "confirm": True, "today": "2024-04-15"})
        restore(self.db, {"path": str(path)})
        self.assertEqual(app_info(self.db, "native")["icon_hash"], result["app"]["icon_hash"])

    def test_group_detail_can_filter_raw_source_across_periods(self):
        merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True})
        for kind, anchor in (("month", "2024-02-01"), ("year", "2024-01-01"), ("all", "2024-02-01")):
            selection = {"kind": kind, "anchor": anchor, "today": "2024-04-15", "app_id": "native"}
            group = app_query(self.db, selection)
            native = app_query(self.db, {**selection, "source_id": "native"})
            flatpak = app_query(self.db, {**selection, "source_id": "flatpak"})
            self.assertEqual(group["current"]["total"], native["current"]["total"] + flatpak["current"]["total"])
            self.assertEqual(native["current"]["total"], 400)
            self.assertEqual(sum(bucket["seconds"] for bucket in flatpak["chart"]), flatpak["current"]["total"])
        with self.assertRaises(ValueError):
            app_query(self.db, {**selection, "source_id": "unknown"})

    def test_editions_remain_separate(self):
        self.metadata("native");self.metadata("flatpak",edition="beta")
        self.assertEqual(suggestions(self.db,{})["suggestions"],[])

    def test_merge_preview_rolls_back_and_combined_peak_is_daily_sum(self):
        preview=merge_preview(self.db,{**self.selection,"app_ids":["native","flatpak"]})
        self.assertEqual(preview["selected"]["current"]["total"],600)
        self.assertEqual(preview["all_time"]["current"]["total"],650)
        self.assertEqual(preview["selected"]["current"]["active_days"],2)
        self.assertEqual(preview["selected"]["current"]["peak"],{"date":"2024-02-01","active":300})
        self.assertNotEqual(app_info(self.db,"native")["canonical_id"],app_info(self.db,"flatpak")["canonical_id"])
        with self.assertRaises(ValueError):merge_apps(self.db,{"app_ids":["native","flatpak"]})
        merge_apps(self.db,{"app_ids":["native","flatpak"],"confirm":True,"name":"Combined"})
        result=app_query(self.db,{**self.selection,"app_id":"flatpak"})
        self.assertEqual(result["current"]["total"],600)
        self.assertEqual(result["app"]["name"],"Combined")
        self.assertEqual(query(self.db,self.selection)["current"]["total"],600)
        self.assertEqual(len(query(self.db,self.selection)["apps"]),1)

    def test_chained_undo_and_post_merge_imports(self):
        self.seed("2024-02-03",{"third":70})
        merge_apps(self.db,{"app_ids":["native","flatpak"],"confirm":True})
        merge_apps(self.db,{"app_ids":["native","third"],"confirm":True})
        self.seed("2024-02-04",{"flatpak":80})
        undo_merge(self.db,{"confirm":True})
        self.assertNotEqual(app_info(self.db,"native")["canonical_id"],app_info(self.db,"third")["canonical_id"])
        undo_merge(self.db,{"confirm":True})
        self.assertEqual(app_query(self.db,{**self.selection,"app_id":"flatpak"})["current"]["total"],280)

    def test_unmerge_review_shows_saved_groups_and_rejects_stale_confirmation(self):
        self.metadata("native", name="Native Editor")
        self.metadata("flatpak", name="Flatpak Editor")
        self.seed("2024-02-03", {"third": 70})
        self.assertIsNone(catalog_page(self.db, {})["undo_preview"])
        merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True, "name": "Editors"})
        first_review = catalog_page(self.db, {"search": "unrelated"})["undo_preview"]
        self.assertEqual(first_review["group"]["name"], "Editors")
        self.assertEqual({app["name"]: app["source_ids"] for app in first_review["restored_apps"]},
                         {"Native Editor": ["native"], "Flatpak Editor": ["flatpak"]})
        merge_apps(self.db, {"app_ids": ["native", "third"], "confirm": True, "name": "All editors"})
        latest_review = catalog_page(self.db, {})["undo_preview"]
        self.assertEqual(latest_review["group"]["name"], "All editors")
        self.assertEqual({app["name"]: app["source_ids"] for app in latest_review["restored_apps"]},
                         {"Editors": ["flatpak", "native"], "third": ["third"]})
        with self.assertRaisesRegex(ValueError, "groups changed"):
            undo_merge(self.db, {"confirm": True, "merge_seq": first_review["seq"]})
        self.assertEqual(app_info(self.db, "third")["name"], "All editors")
        undo_merge(self.db, {"confirm": True, "merge_seq": latest_review["seq"]})
        self.assertEqual(catalog_page(self.db, {})["undo_preview"]["seq"], first_review["seq"])
        undo_merge(self.db, {"confirm": True, "merge_seq": first_review["seq"]})
        self.assertIsNone(catalog_page(self.db, {})["undo_preview"])
        with self.assertRaisesRegex(ValueError, "No merge"):
            undo_merge(self.db, {"confirm": True, "merge_seq": first_review["seq"]})

    def test_selective_group_unmerge_preserves_unrelated_and_nested_groups(self):
        self.seed("2024-02-03", {"third": 70, "fourth": 40, "fifth": 30})
        merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True, "name": "Editors"})
        merge_apps(self.db, {"app_ids": ["native", "third"], "confirm": True, "name": "All editors"})
        merge_apps(self.db, {"app_ids": ["fourth", "fifth"], "confirm": True, "name": "Other"})
        self.seed("2024-02-04", {"flatpak": 80, "fifth": 20})
        groups = merged_groups(self.db, {})
        self.assertEqual(groups["total"], 2)
        selected = next(group for group in groups["groups"] if group["app"]["name"] == "All editors")
        review = selected["review"]
        self.assertEqual({app["name"] for app in review["restored_apps"]}, {"Editors", "third"})
        args = {"confirm": True, "group_id": selected["app"]["canonical_id"],
                "merge_seq": review["seq"], "membership_signature": review["membership_signature"]}
        with self.assertRaisesRegex(ValueError, "changed"):
            undo_merge(self.db, {**args, "membership_signature": "stale"})
        undo_merge(self.db, args)
        self.assertEqual(app_info(self.db, "native")["canonical_id"], app_info(self.db, "flatpak")["canonical_id"])
        self.assertNotEqual(app_info(self.db, "native")["canonical_id"], app_info(self.db, "third")["canonical_id"])
        self.assertEqual(app_info(self.db, "fourth")["canonical_id"], app_info(self.db, "fifth")["canonical_id"])
        self.assertEqual(app_query(self.db, {**self.selection, "app_id": "flatpak"})["current"]["total"], 680)
        self.assertEqual(merged_groups(self.db, {"limit": 1})["total"], 2)
        self.assertNotEqual(merged_groups(self.db, {"limit": 1})["groups"][0]["app"]["canonical_id"],
                            merged_groups(self.db, {"limit": 1, "offset": 1})["groups"][0]["app"]["canonical_id"])

    def test_catalog_shows_all_time_use_and_orders_by_it(self):
        self.seed("2024-02-03", {"third": 5})
        apps = {app["name"]: app for app in catalog_page(self.db, {})["apps"]}
        by_time = [app["seconds"] for app in catalog_page(self.db, {"sort": "time"})["apps"]]
        self.assertEqual(by_time, sorted(by_time, reverse=True))
        self.assertEqual(sum(by_time), self.db.execute("SELECT SUM(seconds) FROM daily_apps").fetchone()[0])
        recent = [app["last_used"] or "" for app in catalog_page(self.db, {"sort": "recent"})["apps"]]
        self.assertEqual(recent, sorted(recent, reverse=True))
        self.assertEqual(recent[0], self.db.execute("SELECT MAX(date) FROM daily_apps WHERE seconds>0").fetchone()[0])
        self.assertTrue(all(app["seconds"] == 0 or app["last_used"] for app in apps.values()))
        with self.assertRaisesRegex(ValueError, "order"):
            catalog_page(self.db, {"sort": "seconds; DROP TABLE sources"})

    def test_selected_review_rejects_later_combination(self):
        self.seed("2024-02-03", {"third": 70})
        merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True})
        group = merged_groups(self.db, {})["groups"][0]
        merge_apps(self.db, {"app_ids": ["native", "third"], "confirm": True})
        with self.assertRaisesRegex(ValueError, "changed"):
            undo_merge(self.db, {"confirm": True, "group_id": group["app"]["canonical_id"],
                                 "merge_seq": group["review"]["seq"],
                                 "membership_signature": group["review"]["membership_signature"]})
        self.assertEqual(len(app_info(self.db, "native")["source_ids"]), 3)

    def test_confirmation_rejects_changed_group_membership(self):
        self.seed("2024-02-03",{"third":70})
        preview=merge_preview(self.db,{**self.selection,"app_ids":["native","flatpak"]})
        merge_apps(self.db,{"app_ids":["native","third"],"confirm":True})
        with self.assertRaises(ValueError):
            merge_apps(self.db,{"app_ids":["native","flatpak"],"confirm":True,"membership_signature":preview["membership_signature"]})

    def test_snapshot_cache_hits_and_identical_imports(self):
        cached=query(self.db,self.selection)
        statements=[];self.db.set_trace_callback(statements.append)
        again=query(self.db,self.selection)
        self.db.set_trace_callback(None)
        self.assertEqual(cached,again)
        self.assertFalse(any("FROM daily_apps" in sql or "FROM days d" in sql for sql in statements),statements)
        result=self.seed("2024-02-01",{"native":100,"flatpak":200})
        self.assertEqual(result["changed_dates"],[])
        self.assertEqual(self.db.execute("SELECT dirty FROM snapshots WHERE kind='month' AND start='2024-02-01'").fetchone()[0],0)

    def test_only_affected_snapshot_dirty_and_rebuilt(self):
        query(self.db,self.selection)
        query(self.db,{**self.selection,"anchor":"2024-03-01"})
        self.seed("2024-02-01",{"native":150,"flatpak":200})
        states=dict(self.db.execute("SELECT start,dirty FROM snapshots WHERE kind='month'"))
        self.assertEqual(states["2024-02-01"],1);self.assertEqual(states["2024-03-01"],0)
        self.assertEqual(query(self.db,self.selection)["current"]["total"],650)

    def test_merge_invalidates_affected_app_snapshots(self):
        query(self.db,self.selection)
        merge_apps(self.db,{"app_ids":["native","flatpak"],"confirm":True})
        merged=app_query(self.db,{**self.selection,"app_id":"native"})
        self.assertEqual(merged["current"]["total"],600)
        self.assertEqual(merged["current"]["active_days"],2)
        undo_merge(self.db,{"confirm":True})
        self.assertEqual(app_query(self.db,{**self.selection,"app_id":"native"})["current"]["total"],400)

    def test_snapshot_and_direct_match_all_periods_and_week_starts(self):
        for kind in ("day","week","month","year","custom","all"):
            for first in (0,1,6):
                payload={**self.selection,"kind":kind,"first_day":first,"start":"2024-01-25","end":"2024-03-10"}
                for app in (None,"native","flatpak"):
                    fn=query if app is None else app_query
                    if app:payload["app_id"]=app
                    self.assertEqual(fn(self.db,payload),fn(self.db,{**payload,"_direct":True}),(kind,first,app))

    def test_background_jobs_bounded_and_finish(self):
        count=0
        while background_work(self.db,{"today":"2024-04-15","first_day":1})["more"]:
            count+=1;self.assertLess(count,30)
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM snapshots WHERE dirty=1").fetchone()[0],0)

    def test_app_pages_and_search_are_bounded(self):
        self.seed("2024-02-03",{f"app{i:03}":1 for i in range(160)})
        one=app_page(self.db,{**self.selection,"limit":500})
        two=app_page(self.db,{**self.selection,"offset":50})
        self.assertEqual(len(one["apps"]),50);self.assertEqual(one["total"],162)
        self.assertTrue({a["canonical_id"] for a in one["apps"]}.isdisjoint({a["canonical_id"] for a in two["apps"]}))
        self.assertEqual(app_page(self.db,{**self.selection,"search":"app159"})["total"],1)
        self.assertLessEqual(len(catalog_page(self.db,{"limit":500})["apps"]),50)

    def test_search_matches_folded_names_and_merged_source_metadata(self):
        self.metadata("native", name="Éditeur Pro", desktop_id="org.example.EditorPro.desktop")
        self.metadata("flatpak", name="Éditeur Studio", component_id="org.example.Studio")
        for page in (catalog_page, app_page):
            with self.subTest(page=page.__name__):
                result = page(self.db, {**self.selection, "search": "  PRO  editeur "})
                self.assertEqual([app["id"] for app in result["apps"]], ["native"])
                result = page(self.db, {**self.selection, "search": "example editorpro"})
                self.assertEqual([app["id"] for app in result["apps"]], ["native"])
                self.assertEqual(page(self.db, {**self.selection, "search": "editorpro missing"})["total"], 0)
        merged = merge_apps(self.db, {"app_ids": ["native", "flatpak"], "confirm": True, "name": "Work"})
        for page in (catalog_page, app_page):
            result = page(self.db, {**self.selection, "search": "work studio editeur"})
            self.assertEqual([app["canonical_id"] for app in result["apps"]], [merged["app"]["canonical_id"]])

    def test_icon_and_merge_backup_roundtrip_and_bad_asset(self):
        icon=self.root/"editor.svg";icon.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16"/></svg>')
        self.metadata("native",icon_path=str(icon));self.metadata("flatpak",icon_path=str(icon))
        self.assertEqual(len(list(asset_directory(self.db).glob("*"))),1)
        icon.unlink();self.metadata("native",icon_path=str(icon),name="")
        self.assertTrue(app_info(self.db,"native")["icon"])
        merge_apps(self.db,{"app_ids":["native","flatpak"],"confirm":True,"name":"Editors"})
        path=self.root/"backup.json";backup(self.db,{"path":str(path)})
        execute(self.db,{"operation":"clear","confirm":True,"today":"2024-04-15"})
        restore(self.db,{"path":str(path)})
        self.assertEqual(app_info(self.db,"flatpak")["name"],"Editors")
        self.assertTrue(app_info(self.db,"flatpak")["icon"])
        undo_merge(self.db,{"confirm":True})
        data=json.loads(path.read_text());data["icons"]["../bad.svg"]="AA==";path.write_text(json.dumps(data))
        with self.assertRaises(ValueError):restore(self.db,{"path":str(path)})
        self.assertEqual(app_query(self.db,{**self.selection,"app_id":"native"})["current"]["total"],400)

    def test_version_one_backup_and_migration_recovery(self):
        path=self.root/"v1.json";backup(self.db,{"path":str(path)})
        data=json.loads(path.read_text());data["version"]=1;data.pop("catalog");data.pop("icons");path.write_text(json.dumps(data))
        restore(self.db,{"path":str(path)})
        self.assertEqual(query(self.db,self.selection)["current"]["total"],600)
        old=self.root/"old.sqlite3"
        legacy=sqlite3.connect(old)
        legacy.execute("CREATE TABLE days(date TEXT PRIMARY KEY,active INTEGER,apps TEXT,source_active INTEGER,source_apps TEXT,offset_active INTEGER,offset_apps TEXT,observed INTEGER)")
        legacy.execute("CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT)")
        legacy.execute("INSERT INTO days VALUES ('2024-02-01',5,'{\"old\":5}',5,'{\"old\":5}',0,'{}',1)")
        legacy.execute("PRAGMA user_version=1");legacy.commit();legacy.close()
        migrated=connect(old)
        self.assertEqual(query(migrated,self.selection)["current"]["total"],5)
        migrated.close();self.assertTrue(list(self.root.glob("before-schema-14-*")))

    def test_failed_migration_is_atomic(self):
        old=self.root/"broken.sqlite3";legacy=sqlite3.connect(old)
        legacy.execute("CREATE TABLE days(date TEXT PRIMARY KEY,active INTEGER,apps TEXT,source_active INTEGER,source_apps TEXT,offset_active INTEGER,offset_apps TEXT,observed INTEGER)")
        legacy.execute("CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT)")
        legacy.execute("INSERT INTO days VALUES ('2024-02-01',5,'invalid',5,'{}',0,'{}',1)")
        legacy.execute("PRAGMA user_version=1");legacy.commit();legacy.close()
        with self.assertRaises(ValueError):connect(old)
        legacy=sqlite3.connect(old)
        self.assertEqual(legacy.execute("PRAGMA user_version").fetchone()[0],1)
        self.assertIsNone(legacy.execute("SELECT name FROM sqlite_master WHERE name='identities'").fetchone());legacy.close()
