// Where every bar of a chart stands while the chart moves to new values. One clock drives all bars, because an
// animation of its own on each of a page's hundred-odd bars costs memory and time on every opening.
.pragma library

// Share of the movement that passes before the last bar starts, when bars rise one after another.
const STAGGER = 0.36;

// Heights as shares of the plot; null stays out of the way as nothing.
function shares(values, count, top) {
    const out = [];
    for (let index = 0; index < count; index++) out.push(Math.max(0, Math.min(1, (values?.[index] ?? 0) / top)));
    return out;
}

// Steep start and long settling, like the interface's other movements.
function eased(time) { return 1 - Math.pow(1 - Math.max(0, Math.min(1, time)), 5); }

function at(from, to, index, progress, staggered) {
    const end = to[index] ?? 0;
    if (progress >= 1) return end;
    const start = from[index] ?? 0;
    const delay = staggered ? STAGGER * index / Math.max(1, to.length) : 0;
    return start + (end - start) * eased((progress - delay) / (staggered ? 1 - STAGGER : 1));
}

function same(first, second) { return first.length === second.length && first.every((value, index) => value === second[index]); }
