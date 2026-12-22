"""The copies the app makes by itself before an upgrade or a restore: what they take, and deleting the older ones.

Why: each one is a complete archive, so after a few updates or moves they take more room than the archive itself, where
nobody looks. The newest always stays. Only files named exactly as the app names them are ever counted or deleted.
Depends only on SQLite, for the archive's folder.
"""

from pathlib import Path
import re

NAME = re.compile(r"before-(?:schema-\d+-(\d{8}T\d{12})\.sqlite3|restore-(\d{8}T\d{12})\.json)")


def copies(db):
    """Newest first, by the time in the name."""
    folder = Path(db.execute("PRAGMA database_list").fetchone()[2]).parent
    found = [(match[1] or match[2], path) for path in folder.iterdir() if (match := NAME.fullmatch(path.name)) and path.is_file()]
    return [path for _, path in sorted(found, reverse=True)]


def summary(db):
    sizes = [path.stat().st_size for path in copies(db)]
    return {"count": len(sizes), "bytes": sum(sizes), "older": len(sizes[1:]), "older_bytes": sum(sizes[1:])}


def delete_older(db, _):
    older = copies(db)[1:]
    freed = sum(path.stat().st_size for path in older)
    for path in older:
        path.unlink()
    return {"deleted": len(older), "freed": freed}
