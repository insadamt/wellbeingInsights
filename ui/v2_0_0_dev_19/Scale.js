// Axis steps people read without thinking: whole minutes and hours for time, 1-2-5 for counts and bytes.
.pragma library

const TIME_STEPS = [1, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400,
    172800, 360000, 720000, 1800000, 3600000];

function decimalStep(rough) {
    const magnitude = Math.pow(10, Math.floor(Math.log10(rough)));
    const lead = rough / magnitude;
    return (lead <= 1 ? 1 : lead <= 2 ? 2 : lead <= 5 ? 5 : 10) * magnitude;
}

// {top, ticks} with two to four steps above zero, choosing the steps that waste the least height.
function axis(peak, time, minimum) {
    const highest = Math.max(peak || 0, minimum || 0);
    if (!(highest > 0)) return {top: time ? 3600 : 1, ticks: [0]};
    const candidates = time ? TIME_STEPS : [decimalStep(highest / 4), decimalStep(highest / 3), decimalStep(highest / 2)];
    let best = null;
    for (const step of candidates) {
        const count = Math.ceil(highest / step - 1e-9);
        if (count < 1 || count > 4 || count === 1 && best !== null) continue;
        if (best === null || count * step < best.step * best.count || best.count === 1) best = {step: step, count: count};
    }
    best = best ?? {step: decimalStep(highest / 3), count: Math.ceil(highest / decimalStep(highest / 3))};
    return {top: best.count * best.step, ticks: Array.from({length: best.count + 1}, (_, index) => index * best.step)};
}
