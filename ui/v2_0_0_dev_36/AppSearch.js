// Normalizes search text for live Today rows. Keep separators in sync with helper/app_search.py.
.pragma library

function normalize(value) {
    return value.toLowerCase().normalize("NFKD").replace(/[\u0300-\u036f]/g, "")
        .replace(/[\s!-/:-@\[-`{-~\u2000-\u206f]+/g, " ").trim();
}

function matches(app, terms) {
    if (!terms.length) return true;
    const text = normalize([app.name, app.id, ...(app.source_ids ?? []), app.search_aliases].join(" "));
    return terms.every(term => text.includes(term));
}
