"""Enrich captured desktop entries using local package/AppStream evidence; depends on stdlib, with no network or app launches."""
import configparser
import os
from pathlib import Path
import xml.etree.ElementTree as ET


def data_roots():
    local = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    values = [local, *[Path(item) for item in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")], local / "flatpak/exports/share", Path("/var/lib/flatpak/exports/share")]
    return list(dict.fromkeys(values))


def components(roots, wanted):
    found = {}
    for root in roots:
        for folder in ("metainfo", "appdata"):
            for path in (root / folder).glob("*.xml"):
                if not wanted:
                    return found
                try:
                    if path.stat().st_size > 1024 * 1024:
                        continue
                    text = path.read_bytes()
                    if b"<!DOCTYPE" in text.upper() or b"<!ENTITY" in text.upper():
                        continue
                    tree = ET.fromstring(text)
                    component = tree.findtext("id")
                    for item in tree.findall("launchable"):
                        desktop = (item.text or "").removesuffix(".desktop")
                        if item.get("type") == "desktop-id" and desktop in wanted and component:
                            found[desktop] = component
                            wanted.remove(desktop)
                except (OSError, ET.ParseError):
                    continue
    return found


def enrich(entries):
    roots = data_roots()
    wanted = {entry.get("desktop_id", "").removesuffix(".desktop") for entry in entries} - {""}
    ids = components(roots, wanted)
    result = []
    for entry in entries:
        item = dict(entry)
        desktop = str(item.get("desktop_id", "")).removesuffix(".desktop")
        item["component_id"] = ids.get(desktop, "")
        item["edition"] = ""
        item["source"] = ""
        for root in roots:
            path = root / "applications" / (desktop + ".desktop")
            if not desktop or "/" in desktop or not path.is_file():
                continue
            try:
                parser = configparser.ConfigParser(interpolation=None, strict=False)
                parser.read(path)
                values = parser["Desktop Entry"]
                command = values.get("Exec", "")
                item["edition"] = "stable"
                item["source"] = "flatpak" if values.get("X-Flatpak") or "flatpak run" in command else "appimage" if any(key.startswith("x-appimage") for key in values) or ".appimage" in command.lower() else "native"
                lowered = " ".join((desktop, values.get("Name", ""), command)).lower()
                for edition in ("nightly", "beta", "alpha", "canary", "insiders", "devel"):
                    if edition in lowered:
                        item["edition"] = edition
                        break
                break
            except (OSError, configparser.Error, KeyError):
                continue
        result.append(item)
    return result
