// Monotone cubic geometry and calendar gaps for the line chart; depends only on JavaScript.
.pragma library

function segments(buckets, width, height, maximum, padding, today) {
    const result = [];
    let group = [];
    for (let i = 0; i < buckets.length; i++) {
        const bucket = buckets[i];
        const date = bucket.day ?? (bucket.date.length === 7 ? bucket.date + "-01" : bucket.date);
        if (!bucket.observed_days || date > today) {
            if (group.length) result.push(group);
            group = [];
            continue;
        }
        group.push({index: i, x: padding + (buckets.length === 1 ? 0.5 : i / (buckets.length - 1)) * Math.max(0, width - padding * 2),
                    y: padding + Math.max(0, height - padding * 2) * (1 - bucket.seconds / Math.max(1, maximum))});
    }
    if (group.length) result.push(group);
    return result;
}

function cubics(points) {
    if (points.length < 2) return [];
    const slopes = [];
    const tangents = [];
    for (let i = 0; i + 1 < points.length; i++)
        slopes.push((points[i + 1].y - points[i].y) / Math.max(0.0001, points[i + 1].x - points[i].x));
    tangents.push(slopes[0]);
    for (let i = 1; i + 1 < points.length; i++)
        tangents.push(slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2);
    tangents.push(slopes[slopes.length - 1]);
    // Fritsch–Carlson limiting keeps every interpolated value within its endpoints.
    for (let i = 0; i < slopes.length; i++) {
        if (slopes[i] === 0) { tangents[i] = 0; tangents[i + 1] = 0; continue; }
        const a = tangents[i] / slopes[i];
        const b = tangents[i + 1] / slopes[i];
        const length = Math.hypot(a, b);
        if (length > 3) {
            tangents[i] = 3 * a / length * slopes[i];
            tangents[i + 1] = 3 * b / length * slopes[i];
        }
    }
    return slopes.map((slope, i) => {
        const start = points[i], end = points[i + 1], step = (end.x - start.x) / 3;
        return {start: start, end: end, c1: {x: start.x + step, y: start.y + step * tangents[i]}, c2: {x: end.x - step, y: end.y - step * tangents[i + 1]}};
    });
}

function valueAt(curve, t) {
    const s = 1 - t;
    return s * s * s * curve.start.y + 3 * s * s * t * curve.c1.y + 3 * s * t * t * curve.c2.y + t * t * t * curve.end.y;
}

function inspect(groups, x, curves) {
    let chosen = -1, distance = Infinity;
    for (let i = 0; i < groups.length; i++) {
        const group = groups[i];
        const gap = Math.max(group[0].x - x, x - group[group.length - 1].x, 0);
        if (gap < distance) { chosen = i; distance = gap; }
    }
    if (chosen < 0) return null;
    const group = groups[chosen];
    const targetX = Math.max(group[0].x, Math.min(group[group.length - 1].x, x));
    if (group.length === 1)
        return {group: chosen, index: group[0].index, x: group[0].x, y: group[0].y};
    const paths = curves ? curves[chosen] : cubics(group);
    const curve = paths.find(part => part.end.x >= targetX) || paths[paths.length - 1];
    const t = (targetX - curve.start.x) / (curve.end.x - curve.start.x);
    return {group: chosen, index: t < 0.5 ? curve.start.index : curve.end.index, x: targetX, y: valueAt(curve, t)};
}

function wheelDirection(angleX, angleY, pixelX, pixelY, shift) {
    if (shift) return "horizontal";
    const x = pixelX || pixelY ? pixelX : angleX;
    const y = pixelX || pixelY ? pixelY : angleY;
    return Math.abs(x) > Math.abs(y) ? "horizontal" : "vertical";
}
