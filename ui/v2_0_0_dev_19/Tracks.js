// The five sources of the app: name, icon, page and how a total reads. Shared by the overview, the dashboard's tiles and
// the comparison of a backup with the archive.
.pragma library
.import "AiFormat.js" as Ai
.import "NetworkFormatDecimal.js" as Bytes
.import "Presentation.js" as Dates

const TRACKS = [
    {id: "screen", label: "Screen time", icon: "schedule", page: "insights", format: value => Dates.compactDuration(value)},
    {id: "keyboard", label: "Key presses", icon: "keyboard", page: "keyboard", format: value => Ai.count(value)},
    {id: "pointing", label: "Clicks", icon: "mouse", page: "pointing", format: value => Ai.count(value)},
    {id: "network", label: "Data", icon: "swap_vert", page: "networkOverview", format: value => Bytes.bytes(value)},
    {id: "ai", label: "AI tokens", icon: "token", page: "aiOverview", format: value => Ai.tokens(value)}
];

function all(tr) { return TRACKS.map(track => Object.assign({}, track, {label: tr(track.label)})); }
function find(id) { return TRACKS.find(track => track.id === id); }
// A source without any record has no total, which is not the same as none.
function total(track, value) { return value === null || value === undefined ? "—" : track.format(value); }
