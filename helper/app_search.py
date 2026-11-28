"""App-name and identity search for catalog and period pages, using SQLite and Unicode normalization."""
import re
import unicodedata


def normalize(value):
    value = unicodedata.normalize("NFKD", value.lower())
    value = re.sub(r"[\u0300-\u036f]", "", value)
    return " ".join(re.split(r"[\s!-/:-@\[-`{-~\u2000-\u206f]+", value.strip())).strip()


def source_search_fields(source):
    return (source["raw_id"], source["name"], source["desktop_id"], source["component_id"])


def search_filter(db, value):
    terms = normalize(str(value)).split()
    if not terms:
        return ""

    def matches(name, aliases):
        text = normalize(name + " " + (aliases or ""))
        return all(term in text for term in terms)

    # The predicate runs only for searches. Unfiltered reports keep their existing SQL path.
    db.create_function("app_search_matches", 2, matches, deterministic=True)
    return """ AND app_search_matches(i.name, (
        SELECT group_concat(s.raw_id || ' ' || s.name || ' ' || s.desktop_id || ' ' || s.component_id, ' ')
        FROM sources s WHERE s.identity_id = i.id
    ))"""
