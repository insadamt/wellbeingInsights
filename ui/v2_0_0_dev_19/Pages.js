// Every destination once: its group, icon, label, and whether the shared period applies to it.
// The sidebar, the header and the keyboard order all read this list.
.pragma library

const GROUPS = [
    {id: "", label: "", pages: ["overview"]},
    {id: "wellbeing", label: "Wellbeing", pages: ["insights", "apps"]},
    {id: "devices", label: "Devices", pages: ["keyboard", "pointing", "screens", "manageDevices"]},
    {id: "network", label: "Network", pages: ["networkOverview", "networkInterfaces", "networkConnections", "networkHistory"]},
    {id: "ai", label: "AI", pages: ["aiOverview", "aiAgents", "aiModels", "aiAccounts"]},
    {id: "settings", label: "", pages: ["settings"]}
];

const PAGES = {
    overview: {icon: "dashboard", label: "Overview", title: "Overview", period: true},
    insights: {icon: "schedule", label: "Screen time", title: "Screen time", period: true},
    apps: {icon: "apps", label: "Apps", title: "Apps", period: false},
    keyboard: {icon: "keyboard", label: "Keyboard", title: "Keyboard", period: true},
    pointing: {icon: "mouse", label: "Mouse & touchpad", title: "Mouse & touchpad", period: true},
    screens: {icon: "monitor", label: "Screens", title: "Screens", period: true},
    manageDevices: {icon: "devices_other", label: "Manage devices", title: "Manage devices", period: false},
    networkOverview: {icon: "swap_vert", label: "Traffic", title: "Network traffic", period: true},
    networkInterfaces: {icon: "settings_ethernet", label: "Interfaces", title: "Interfaces", period: true},
    networkConnections: {icon: "wifi", label: "Networks", title: "Networks", period: true},
    networkHistory: {icon: "history", label: "Wi-Fi sessions", title: "Wi-Fi sessions", period: true},
    aiOverview: {icon: "token", label: "Usage", title: "AI usage", period: true},
    aiAgents: {icon: "smart_toy", label: "Agents", title: "Agents", period: true},
    aiModels: {icon: "neurology", label: "Models", title: "Models", period: true},
    aiAccounts: {icon: "manage_accounts", label: "Accounts", title: "Accounts", period: false},
    settings: {icon: "settings", label: "Settings", title: "Settings", period: false}
};

// Older entry points still ask for the two settings pages that are now one.
const ALIASES = {archive: "settings", tracking: "settings"};

const ORDER = GROUPS.reduce((all, group) => all.concat(group.pages), []);

function resolve(page) { return ALIASES[page] ?? page; }
function exists(page) { return PAGES[page] !== undefined; }
function groupOf(page) { return GROUPS.find(group => group.pages.includes(page))?.id ?? ""; }

// One persistent host may serve several destinations of its group.
function hostOf(page) { return page.startsWith("network") ? "network" : page.startsWith("ai") ? "ai" : page; }

function neighbour(page, step) {
    const index = ORDER.indexOf(page);
    return ORDER[(index + step + ORDER.length) % ORDER.length];
}
