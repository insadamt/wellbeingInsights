// Mirrors items placed by coordinates for right-to-left languages; anchors and rows already mirror themselves.
.pragma library

// Left edge of an item that would start at `x` in a left-to-right layout `room` wide.
function place(rtl, room, x, width) { return rtl ? room - x - width : x; }
