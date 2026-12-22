// Projects live DMS samples onto the saved screen-time archive using the archive reset rules.
.pragma library

// DMS notifications and history use the same DayUsage shape.
// Sort app IDs in the signature so reordered duplicates are free.
function daySample(day, date) {
    if (!day || day.date !== date || !Number.isSafeInteger(day.active) || day.active < 0
            || !day.apps || typeof day.apps !== "object" || Array.isArray(day.apps))
        return null;
    const entries = Object.keys(day.apps).sort().map(id => [id, day.apps[id]]);
    let used = 0;
    for (const [id, seconds] of entries) {
        if (!id || id.length > 4096 || !Number.isSafeInteger(seconds) || seconds < 0)
            return null;
        used += seconds;
        if (used > day.active)
            return null;
    }
    return {
        day: {date: date, active: day.active, apps: day.apps},
        signature: JSON.stringify([date, day.active, entries])
    };
}

// Total of a finished day at one minute, from the notes taken while it ran, or null when they leave more than 20
// minutes open. Use cannot run faster than the clock, which bounds it from both sides. Twin of helper/running_total.py.
function totalAt(points, minute) {
    for (let index = 1; index < (points?.length ?? 0); index++) {
        const [before, low] = points[index - 1], [after, high] = points[index];
        if (minute < before || minute > after) continue;
        const least = Math.max(low, high - (after - minute) * 60), most = Math.min(high, low + (minute - before) * 60);
        return most >= least && most - least <= 1200 ? Math.round((least + most) / 2) : null;
    }
    return null;
}

// DMS reports up to two minutes it has not saved yet, and a crash or a suspend takes them back. A counter that returns that
// much short is the same count, not a new one. Twin of continues() in helper/store.py.
function continues(active, apps, sample) {
    return active - sample.active <= 120 && Object.keys(apps).every(id => apps[id] - (sample.apps[id] ?? 0) <= 120);
}

// Compose against the last SQLite baseline without reading it on every event.
// Replay reset checkpoints exactly as the archive does.
function liveReport(saved, basis, samples, nameFor, minute) {
    if (!saved || !basis) return saved;
    let raw = basis.counters.active;
    let rawApps = basis.counters.apps;
    let offset = basis.counters.offset;
    const offsets = Object.assign(Object.create(null), basis.counters.offset_apps);
    for (const sample of samples) {
        if (sample.active < raw) {
            if (continues(raw, rawApps, sample)) continue;
            offset += raw;
            for (const id of Object.keys(rawApps)) offsets[id] = (offsets[id] || 0) + rawApps[id];
        }
        raw = sample.active;
        rawApps = sample.apps;
    }

    const date = saved.current.start;
    const total = offset + raw;
    const now = new Date(), paced = totalAt(basis.pace, minute ?? now.getHours() * 60 + now.getMinutes());
    const previous = paced === null ? saved.previous : Object.assign({}, saved.previous, {total: paced});
    const comparisonBasis = paced === null ? saved.comparison_basis : Object.assign({}, saved.comparison_basis, {mode: "elapsed"});
    const available = samples.length ? !!previous?.observed_days : saved.comparison.available;
    const change = (value, prior) => ({
        seconds: available ? value - prior : null,
        percent: available && prior ? (value - prior) / prior * 100 : null
    });
    // Twin of marked() in helper/pacing.py: below all of yesterday, a day that still runs is not less yet.
    const counted = (value, prior) => Object.assign(change(value, prior), saved.comparison_basis?.whole && available && value < prior ? {open: true} : {});
    const canonical = Object.create(null);
    for (const id of new Set(Object.keys(offsets).concat(Object.keys(rawApps)))) {
        const key = Object.prototype.hasOwnProperty.call(basis.aliases, id) ? basis.aliases[id] : "live:" + id;
        const info = Object.prototype.hasOwnProperty.call(basis.identities, key) ? basis.identities[key]
            : {id: id, canonical_id: id, name: nameFor(id) || id, icon: "", source_ids: [id]};
        if (!canonical[key]) canonical[key] = Object.assign({}, info, {seconds: 0});
        canonical[key].seconds += (offsets[id] || 0) + (Object.prototype.hasOwnProperty.call(rawApps, id) ? rawApps[id] : 0);
    }
    for (const key of Object.keys(basis.previous_apps)) {
        if (!canonical[key] && Object.prototype.hasOwnProperty.call(basis.identities, key))
            canonical[key] = Object.assign({}, basis.identities[key], {seconds: 0});
    }
    const apps = Object.keys(canonical).map(key => {
        const app = canonical[key];
        app.share = total ? app.seconds / total * 100 : 0;
        app.delta = counted(app.seconds, Object.prototype.hasOwnProperty.call(basis.previous_apps, key) ? basis.previous_apps[key] : 0);
        return app;
    }).sort((a, b) => b.seconds - a.seconds || String(a.canonical_id).localeCompare(String(b.canonical_id)));
    // Without a current DMS sample, keep archived stats (including the
    // distinction between observed zero and no data), but page apps locally.
    const localApps = {apps: apps.slice(0, 50), apps_total: apps.length, today_apps: apps};
    const prior = previous?.total ?? 0;
    if (!samples.length)
        return Object.assign({}, saved, localApps, paced === null ? {} : {previous: previous, comparison_basis: comparisonBasis, total_delta: counted(saved.current.total, prior)});
    const appUsage = apps.reduce((sum, app) => sum + app.seconds, 0);
    return Object.assign({}, saved, localApps, {
        current: Object.assign({}, saved.current, {
            total: total, screen_total: total, app_usage: appUsage, average: total, share: total ? 100 : 0,
            observed_days: 1, available: true, active_days: total ? 1 : 0, peak: {date: date, active: total}
        }),
        comparison: Object.assign({}, saved.comparison, {
            available: available, current_observed_days: 1,
            reason: !available ? "no_previous_records" : prior ? "recorded_totals" : "zero_baseline"
        }),
        total_delta: counted(total, prior), app_usage_delta: paced === null ? counted(appUsage, previous?.app_usage ?? 0) : {seconds: null, percent: null},
        previous: previous, comparison_basis: comparisonBasis, average_delta: change(total, previous?.average ?? 0),
        chart: [{date: date, seconds: total, observed_days: 1}]
    });
}
