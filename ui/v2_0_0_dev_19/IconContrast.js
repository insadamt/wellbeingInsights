// Tells when an icon would vanish into the surface behind it; remembers each icon's brightness so a file is read once.
.pragma library

// Below this contrast even the icon's most distinct colour melts into the background.
const FAINT = 1.5;
const known = {};

function linear(value) { return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4); }
function luminance(color) { return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b); }
function contrast(first, second) { return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05); }

function remember(source, colors) {
    if (!colors?.length) return null;
    known[source] = Array.from(colors).map(luminance);
    return known[source];
}

function recall(source) { return known[source] ?? null; }

function vanishes(tones, surface) {
    if (!tones?.length) return false;
    const behind = luminance(surface);
    return tones.every(tone => contrast(tone, behind) < FAINT);
}
