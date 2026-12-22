// Formats measured Network counts and rates while keeping missing data distinct from zero.
.pragma library
.import "Presentation.js" as Dates

function bytes(value, speed = false) {
    if (value === null || value === undefined) return "—";
    const units = ["B", "KB", "MB", "GB", "TB", "PB", "EB"];
    let amount = Math.abs(Number(value));
    let index = 0;
    while (amount >= 1000 && index < units.length - 1) {
        amount /= 1000;
        index++;
    }
    return (value < 0 ? "−" : "") + amount.toLocaleString(Qt.locale(), "f", index && amount < 100 ? 1 : 0)
        + " " + units[index] + (speed ? "/s" : "");
}

// "8.2 KB/s in, 19.1 KB/s out". Arrows stay reserved for changes.
function pair(tr, rx, tx, speed = false) {
    return tr("%1 in, %2 out").arg(bytes(rx, speed)).arg(bytes(tx, speed));
}

function change(delta) {
    if (!delta) return "";
    return (delta.seconds > 0 ? "+" : "") + bytes(delta.seconds);
}
