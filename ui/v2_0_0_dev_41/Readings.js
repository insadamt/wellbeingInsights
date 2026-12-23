// Small readings shared by report pages: the highest bucket and a trend entry's value for one measure.
.pragma library

function highest(points) {
    return (points ?? []).reduce((best, point) => point.value > 0 && (!best || point.value > best.value) ? point : best, null);
}
function trend(entries, measure) {
    return (entries ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed, value: entry.values?.[measure] ?? 0}));
}
