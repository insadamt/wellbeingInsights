.pragma library

function cardDimensions(width, font, inset, gap) {
    const inner = Math.max(0, width - inset * 2);
    const stacked = inner < font * 41;
    const results = Math.min(font * 12, inner * 0.26);
    const share = Math.min(font * 13, inner * 0.25);
    const chevron = font;
    return {inner, stacked, results, share, chevron,
            identity: Math.max(0, inner - results - share - chevron - gap * 3)};
}
