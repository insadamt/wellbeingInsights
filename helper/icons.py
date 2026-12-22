"""Content-addressed local icon preservation; depends on stdlib and the archive's state directory."""
import base64
import hashlib
from pathlib import Path
import re

MAX_ICON_BYTES = 1024 * 1024
ASSET_PATTERN = r"[a-f0-9]{64}\.(png|svg|webp|jpg|jpeg|ico|xpm)"


def asset_directory(db):
    return Path(db.execute("PRAGMA database_list").fetchone()[2]).parent / "icons"


def validate_icon(data, suffix):
    if not data or len(data) > MAX_ICON_BYTES:
        raise ValueError("Icon exceeds the 1 MiB limit")
    if suffix == "png" and data.startswith(b"\x89PNG\r\n\x1a\n"):
        return
    if suffix == "webp" and data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return
    if suffix in ("jpg", "jpeg") and data.startswith(b"\xff\xd8\xff"):
        return
    if suffix == "ico" and data.startswith(b"\x00\x00\x01\x00"):
        return
    if suffix == "xpm" and data.lstrip().startswith((b"/* XPM */", b"! XPM2")):
        return
    if suffix == "svg":
        import xml.etree.ElementTree as ET
        if b"<!DOCTYPE" in data.upper() or b"<!ENTITY" in data.upper():
            raise ValueError("External SVG declarations are unsupported")
        text = data.decode("utf-8")
        if "@import" in text.lower() or any(not value.strip(" \t\r\n\"'").startswith("#") for value in re.findall(r"url\(([^)]*)\)", text, re.I)):
            raise ValueError("External SVG styles are unsupported")
        root = ET.fromstring(data)
        if root.tag.split("}")[-1] != "svg":
            raise ValueError("Invalid SVG icon")
        for item in root.iter():
            if item.tag.split("}")[-1] in ("script", "foreignObject"):
                raise ValueError("Active SVG content is unsupported")
            for key, value in item.attrib.items():
                if key.split("}")[-1] == "href" and not value.startswith("#"):
                    raise ValueError("External SVG resources are unsupported")
        return
    raise ValueError("Unsupported archived icon format")


def save_icon(db, data, suffix):
    validate_icon(data, suffix)
    name = hashlib.sha256(data).hexdigest() + "." + suffix
    directory = asset_directory(db)
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = directory / name
    if not path.exists():
        path.write_bytes(data)
        path.chmod(0o600)
    return name


def copy_icon(db, value):
    if not isinstance(value, str) or not value:
        return ""
    from urllib.parse import unquote, urlparse
    from xml.etree.ElementTree import ParseError
    # DMS names a web app's plain picture this way; a themed icon has no file behind the prefix and stays unsaved.
    if value.startswith("image://icon//"):
        value = value.removeprefix("image://icon/")
    parsed = urlparse(value)
    if parsed.scheme not in ("", "file") or parsed.netloc:
        return ""
    path = Path(unquote(parsed.path))
    if not path.is_absolute() or not path.is_file() or path.stat().st_size > MAX_ICON_BYTES:
        return ""
    try:
        return save_icon(db, path.read_bytes(), path.suffix.lower().lstrip("."))
    except (ValueError, OSError, ParseError):
        return ""


def icon_url(db, name):
    if not name or not re.fullmatch(ASSET_PATTERN, name):
        return ""
    path = asset_directory(db) / name
    return path.as_uri() if path.is_file() else ""


def encoded_assets(db):
    for path in sorted(asset_directory(db).glob("*")):
        if icon_url(db, path.name):
            yield path.name, base64.b64encode(path.read_bytes()).decode("ascii")


def decode_asset(name, value):
    if not isinstance(name, str) or not re.fullmatch(ASSET_PATTERN, name) or not isinstance(value, str) or len(value) > MAX_ICON_BYTES * 2:
        raise ValueError("Invalid backup icon")
    data = base64.b64decode(value, validate=True)
    validate_icon(data, name.split(".")[-1])
    if hashlib.sha256(data).hexdigest() != name.split(".")[0]:
        raise ValueError("Icon checksum mismatch")
    return data
