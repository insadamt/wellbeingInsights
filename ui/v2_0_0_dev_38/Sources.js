// Readable names of app sources. The same app can be recorded several times: installed twice, or opened as a web app.
// A source is told apart by how it was installed, then by what its ID stands for, never by a bare hash.
.pragma library

const INSTALLS = {native: "Native", flatpak: "Flatpak", appimage: "AppImage", snap: "Snap", web: "Web app"};
const EDITIONS = {beta: "Beta", development: "Development", dev: "Development", nightly: "Nightly"};

// Browsers name an installed site "chrome-<host>__<path>-<profile>"; WebContainer uses a random ID.
function webApp(id) {
    const site = /^(?:chrome|chromium|brave|msedge|vivaldi|helium)-([^_]+(?:\.[^_]+)*)__(.*)-[^-]+$/i.exec(id);
    if (site) return {kind: "Web app", hint: site[1].replace(/^www\./, "") + (site[2] ? "/" + site[2].replace(/_/g, "/").replace(/\/+$/, "") : "")};
    const container = /^webcontainer-([0-9a-f]+)$/i.exec(id);
    return container ? {kind: "Web container", hint: container[1].slice(0, 6)} : null;
}
function kind(source, tr) {
    const web = webApp(source.raw_id);
    if (web) return tr(web.kind);
    const parts = [INSTALLS[String(source.source || "").toLowerCase()], EDITIONS[String(source.edition || "").toLowerCase()]];
    return parts.filter(part => part).map(part => tr(part)).join(" · ");
}
function hint(source) { return webApp(source.raw_id)?.hint ?? source.raw_id; }
// "Web app · pinterest.com", "Flatpak · com.usebottles.bottles"
function describe(source, tr) { return [kind(source, tr), hint(source)].filter(part => part).join(" · "); }
// An app without a known name is recorded under its ID; a web app's address reads better than that.
function title(app) {
    const web = app?.name && (app.source_ids ?? [app.id]).includes(app.name) ? webApp(app.name) : null;
    return web ? web.hint : app?.name ?? "";
}
function plain(source, tr) {
    const name = source.name || hint(source), type = kind(source, tr);
    return type ? name + " · " + type : name;
}
function label(source, all, tr) {
    const text = plain(source, tr);
    return all.filter(other => plain(other, tr) === text).length > 1 ? text + " (" + hint(source) + ")" : text;
}
