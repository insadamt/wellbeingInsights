// Colours of change: less is green, more is red, on every page. The theme's red is lifted towards the text colour
// until small text reaches 4.5:1 on the page, because a saturated red on black does not.
.pragma library

function channel(value) { return value <= 0.03928 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4); }
function luminance(color) { return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b); }
function contrast(first, second) {
    const a = luminance(first), b = luminance(second);
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}
function readable(color, ground, ink) {
    for (let amount = 0; amount < 1; amount += 0.08) {
        const mixed = Qt.rgba(color.r + (ink.r - color.r) * amount, color.g + (ink.g - color.g) * amount, color.b + (ink.b - color.b) * amount, 1);
        if (contrast(mixed, ground) >= 4.5) return mixed;
    }
    return ink;
}
// Some light themes keep the pastel red made for dark ones; mixed with ink it would no longer read as red.
function increase(theme) {
    const own = luminance(theme.surface) < 0.4 ? Qt.rgba(1, 0.42, 0.4, 1) : Qt.rgba(0.73, 0.11, 0.11, 1);
    return readable(contrast(theme.error, theme.surface) >= 2.5 ? theme.error : own, theme.surface, theme.surfaceText);
}
function caution(theme) { return readable(theme.warning, theme.surface, theme.surfaceText); }
function decrease(theme) {
    return readable(luminance(theme.surface) < 0.4 ? Qt.rgba(0.4, 0.733, 0.416, 1) : Qt.rgba(0.106, 0.478, 0.216, 1), theme.surface, theme.surfaceText);
}
// Black or white, whichever reads better on a filled colour.
function over(color) { return luminance(color) > 0.179 ? Qt.rgba(0, 0, 0, 1) : Qt.rgba(1, 1, 1, 1); }
