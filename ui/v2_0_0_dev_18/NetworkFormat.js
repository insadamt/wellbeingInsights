// Formats measured Network counts and rates while keeping missing data distinct from zero.
.pragma library
.import "Presentation.js" as Dates

function bytes(value, speed = false) {
    if (value === null || value === undefined) return "—";
    const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB", "EiB"];
    let amount = Math.abs(Number(value));
    let index = 0;
    while (amount >= 1024 && index < units.length - 1) {
        amount /= 1024;
        index++;
    }
    return (value < 0 ? "−" : "") + amount.toLocaleString(Qt.locale(), "f", index && amount < 100 ? 1 : 0)
        + " " + units[index] + (speed ? "/s" : "");
}

function pair(rx, tx, speed = false) {
    return "↓ " + bytes(rx, speed) + "  ↑ " + bytes(tx, speed);
}

function change(delta) {
    if (!delta) return "";
    return (delta.seconds > 0 ? "+" : "") + bytes(delta.seconds);
}

function duration(milliseconds) {
    if (milliseconds === null || milliseconds === undefined) return "—";
    const seconds = Math.round(milliseconds / 1000);
    if (seconds < 60) return seconds + " s";
    const minutes = Math.floor(seconds / 60);
    if (minutes < 60) return minutes + " min " + (seconds % 60) + " s";
    return Math.floor(minutes / 60) + " h " + (minutes % 60) + " min";
}

function timestamp(milliseconds) {
    return Dates.syncLabel(new Date(milliseconds).toISOString(), Qt.locale());
}
