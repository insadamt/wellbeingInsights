// Result identity guards for independent overview/detail requests; no UI or storage dependencies.
.pragma library

function matches(report, token, appId) {
    return !!token && !!report && report.request_token === token && (!appId || report.app_id === appId);
}
