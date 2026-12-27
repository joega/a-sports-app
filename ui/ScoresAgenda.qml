import QtQuick
import "../scores/model/GameTime.js" as GameTime

// Read the same 35-day windows as TeamSchedule. Opening this view is
// cache-only. A deliberate Load can use up to eight favorites at a time.
QtObject {
    id: agenda
    required property var host
    readonly property var service: host.feed.schedule
    property var query: null
    property var batch: null
    readonly property bool active: host.expanded && !!query
    readonly property bool foreground: ["Schedule", "Calendar"].includes(host.owner.overlay)
    readonly property var candidates: !active ? [] : (query.id ? [query.id] : host.favorites)
        .filter(id => host.model.enabledLeagues.includes(id.split(":")[0]))
    readonly property var allowed: candidates.filter(id => !host.radio.standingsHidden(id.split(":")[0]))
    readonly property var ids: !active ? [] : service.selection(allowed.slice(0,8),query.page).ids
    readonly property var table: active && ids.length ? service.table(ids,query.page) : null
    readonly property bool busy: active && (foreground || (!!service.run && service.run !== batch))

    function release() {
        if (batch && !foreground && service.run === batch) service.cancel();
        batch = null;
    }
    function clear() {
        release();
        query = null;
    }
    function browse(args) {
        if (args.active !== true) { clear(); return; }
        if (typeof args.id !== "string" || (args.id && !Object.prototype.hasOwnProperty.call(host.model.teams,args.id))
                || !Number.isInteger(args.page) || Math.abs(args.page) > 9) return;
        release();
        query = {id:args.id, page:args.page, recent:args.recent === true};
    }
    function load() {
        if (!active || busy || !ids.length || service.run || service.masked) return;
        if (service.load(ids,!!table?.hasData,query.page)) batch = service.run;
    }
    onActiveChanged: if (!active) clear()
    onForegroundChanged: if (foreground) batch = null
    onIdsChanged: if (batch) release()

    function project(g) {
        function side(t) {
            const known = host.model.teams[t.id];
            return {id:t.id, name:(known?.name || t.name || t.abbreviation || t.id).slice(0,80),
                code:known?.code || t.abbreviation || "–", favorite:host.favorites.includes(t.id)};
        }
        const done = g.status === "final";
        const scored = (done || ["live","intermission"].includes(g.status))
            && Number.isFinite(g.awayScore) && Number.isFinite(g.homeScore);
        return {id:g.id, date:g.dateKey.replace(/-/g,""), a:side(g.awayTeam), b:side(g.homeTeam),
            league:host.model.leagueName(g.league), score:scored ? g.awayScore + " – " + g.homeScore : "",
            detail: g.status === "scheduled" ? (g.timeKnown && GameTime.format(g.startTime)) || qsTr("Time TBD")
                : done ? qsTr("Final") : g.status === "postponed" ? qsTr("Postponed") : qsTr("In progress")};
    }
    readonly property var snapshot: {
        if (!active) return {};
        const hidden = service.masked || (candidates.length > 0 && !allowed.length);
        const games = !table || hidden ? [] : table.games.filter(g => {
            if (host.radio.standingsHidden(g.league)) return false;
            return query.recent ? g.status === "final" && g.dateKey <= service.today
                : ["live","intermission"].includes(g.status)
                    || (g.dateKey >= service.today && ["scheduled","postponed"].includes(g.status));
        });
        if (query.recent) games.reverse();
        return {id:query.id, name:query.id ? host.team(query.id).name : "", page:query.page, recent:query.recent, hidden, busy,
            start:table?.startDate.replace(/-/g,"") || "", end:table?.endDate.replace(/-/g,"") || "",
            ready:!!table?.hasData, loading:!!table?.loading, canLoad:!!table && (table.canRefresh || !service.live) && !table.loading && !busy && !hidden,
            message:table?.message || "", count:ids.length, total:candidates.length,
            games:games.slice(0,128).map(project), more:games.length > 128};
    }
    function push() { if (host.expanded) host.bridge.publish("agenda", snapshot); }
    onSnapshotChanged: Qt.callLater(push)
}
