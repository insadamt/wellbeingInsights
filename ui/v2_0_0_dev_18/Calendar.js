// Local-calendar draft selection and grid geometry; depends on Presentation date validation.
.pragma library
.import "Presentation.js" as Dates

function shiftMonth(key, count) {
    const date = Dates.parseDate(key);
    date.setDate(1);
    date.setMonth(date.getMonth() + count);
    return Dates.dateKey(date);
}

function shiftDay(key, count) {
    const date = Dates.parseDate(key);
    date.setDate(date.getDate() + count);
    return Dates.dateKey(date);
}

function cells(display, firstDay) {
    const month = Dates.parseDate(display);
    month.setDate(1);
    const date = new Date(month);
    date.setDate(date.getDate() - (date.getDay() - firstDay + 7) % 7);
    const result = [];
    for (let i = 0; i < 42; i++) {
        result.push({key: Dates.dateKey(date), day: date.getDate(), inMonth: date.getMonth() === month.getMonth()});
        date.setDate(date.getDate() + 1);
    }
    return result;
}

function choose(draft, key) {
    if (draft.kind !== "custom") return Object.assign({}, draft, {anchor: key});
    if (!draft.start || draft.end || key < draft.start)
        return {kind: "custom", start: key, end: ""};
    return {kind: "custom", start: draft.start, end: key};
}

function highlighted(key, draft, firstDay) {
    if (draft.kind === "custom") return !!draft.start && key >= draft.start && key <= (draft.end || draft.start);
    if (draft.kind === "month") return key.slice(0, 7) === draft.anchor?.slice(0, 7);
    if (draft.kind === "year") return key.slice(0, 4) === draft.anchor?.slice(0, 4);
    if (draft.kind === "week" && Dates.parseDate(draft.anchor)) {
        const date = Dates.parseDate(draft.anchor);
        const offset = (date.getDay() - firstDay + 7) % 7;
        const start = shiftDay(draft.anchor, -offset);
        return key >= start && key <= shiftDay(start, 6);
    }
    return key === draft.anchor;
}
