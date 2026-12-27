import QtQuick
import "../scores/model/FollowingGames.js" as Following
import "../scores/model/FavoritePresentation.js" as Favorites
import "../scores/model/GameDetailModel.js" as Details
import "../scores/model/SpoilerPresentation.js" as Spoilers
import "GameIdentity.js" as Identity
import "StandingsPresentation.js" as Table
import "BroadcastDiscovery.js" as Discovery

// Never serialize a provider record. The native bar lives on today's feed,
// even when the app, popup and detached boards are browsing different dates.
QtObject {
    id: panel
    required property var owner
    required property var model
    readonly property var bridge: owner.desktopService?.scoresPanel ?? null
    readonly property bool watching: !!bridge?.connected
    readonly property bool expanded: !!bridge?.expanded
    readonly property var feed: model.source
    readonly property var radio: owner.session?.radio
    readonly property var tables: feed.standings
    readonly property ScoresAgenda calendar: ScoresAgenda { host: panel }
    property string date: ""
    property string scope: "following"
    property string selected: ""
    property bool showingTable: false
    property bool revealed: false
    property int offset: 0
    property var latestEdit: null
    property bool picking: false
    property string filter: "all"
    property string teamFilter: ""
    readonly property var alertKeys: ["alerts", "startAlerts", "scoreAlerts", "closeAlerts", "finalAlerts", "reminders"]
    readonly property var preferences: {
        if (!expanded) return null;
        const options = {};
        for (const key of alertKeys) options[key] = owner.daily[key];
        return {options, spoiler: radio.spoilerMode,
            leagues: model.leagues.map(l => ({id: l.id, name: l.displayName, enabled: model.enabledLeagues.includes(l.id),
                followed: model.followedLeagues.includes(l.id), rank: model.followedLeagues.indexOf(l.id)}))};
    }
    // Keep the directory out of the normal score path. Include temporary
    // college teams supplied by a visible slate and picks on disabled leagues.
    readonly property var directory: expanded && picking
        ? {teams: Array.from(new Set(favorites.concat(Object.keys(model.teams)))).map(team)} : {}
    function pushDirectory() { if (expanded) bridge.publish("directory", directory); }
    function pushPreferences() { if (expanded) bridge.publish("preferences", preferences); }
    onDirectoryChanged: Qt.callLater(pushDirectory)
    onPreferencesChanged: Qt.callLater(pushPreferences)
    readonly property string league: model.enabledLeagues.includes(scope) ? scope : ""
    readonly property string today: watching ? feed.today.replace(/-/g, "") : ""
    readonly property var request: expanded && date && !showingTable ? {date, league} : null
    readonly property bool hiddenTable: expanded && (tables.masked || radio.standingsHidden(league))
    readonly property string tableId: expanded && showingTable && !hiddenTable && tables.leagues.includes(league) ? league : ""
    readonly property var statuses: !expanded ? {} : date ? feed.statuses(false, date) : feed.liveStatusByLeague
    readonly property string health: expanded ? model.rowHealth(statuses) : "{}"
    readonly property var slate: !expanded || showingTable ? {} : model.gamesOn(date, JSON.parse(health))
    readonly property var visibleRows: expanded ? radio.project(slate) : {}
    readonly property bool trayActive: !!owner.desktopService?.available && !!owner.session?.loaded
    readonly property var favorites: watching || trayActive ? Array.from(model.favoriteTeams) : []
    readonly property int minute: watching ? Math.floor(feed.nowMs / 60000) : 0

    function team(id) {
        const t = model.teams[id];
        return {id, name: (t?.name || id).slice(0, 80), code: (t?.code || "–").slice(0, 12), favorite: favorites.includes(id)};
    }
    function masked(id) {
        // A reveal inside the main app must never unmask the desktop.
        return radio.spoilerMode || !!visibleRows[id]?.masked;
    }
    function game(row) {
        const result = {id: row.id, a: team(row.a), b: team(row.b), league: model.leagueName(row.league),
            watched: !!model.watches[row.id], venue: (row.venue || "").slice(0, 100), tv: (row.tv || "").slice(0, 100)};
        if (row.masked)
            return Object.assign(result, {masked: true});
        return Object.assign(result, {state: row.status, detail: row.detail.slice(0, 80), score: row.score,
            stale: row.stale, live: row.live, finished: row.finished, result: row.result,
            canWatch: !masked(row.id) && model.canWatch(row.id, row)});
    }
    // Like Sportray, use today's followed games even if a different day or
    // league is open in the app. Never populate the tray from revealed data.
    // Commit IDs and rows together. QML can otherwise update one binding
    // before the other when a game leaves the live feed.
    readonly property var todaySnapshot: {
        if ((!watching && !trayActive) || radio.spoilerMode) return null;
        const live = radio.liveRows;
        const followed = Following.selectRows(Object.keys(live).sort(), live, favorites, model.watches, model.followedLeagues);
        return followed.some(id => live[id].masked) ? null : {live, followed};
    }
    readonly property var trayLines: {
        if (!trayActive) return [];
        if (!todaySnapshot) return [qsTr("Scores hidden")];
        const {live, followed} = todaySnapshot;
        if (!followed.length) return [qsTr("No followed games available today")];
        const lines = followed.slice(0, 12).map(id => {
            const row = live[id];
            return [team(row.a).code, row.score || "@", team(row.b).code, "·", row.detail,
                row.stale ? qsTr("(cached)") : ""].filter(Boolean).join(" ");
        });
        if (followed.length > lines.length)
            lines.push(qsTr("%1 more in Following").arg(followed.length - lines.length));
        return lines;
    }
    onTrayLinesChanged: if (trayActive) owner.desktopService.setFollowing(trayLines)
    function ambient() {
        if (!todaySnapshot) return {hidden: true};
        const {live, followed} = todaySnapshot;
        const allowed = new Set(followed);
        const games = feed.liveGames.filter(g => allowed.has(g.id) && !live[g.id].stale);
        const state = Favorites.selectBarState(games, favorites, minute * 60000);
        const row = state.count > 1 ? null : live[state.game?.id] ?? live[followed[0]];
        return {kind: state.kind, count: state.count, game: row ? game(row) : null,
            start: row?.status === "scheduled" ? row.start : 0,
            now: state.kind === "favorite-starting-soon" ? minute * 60000 : 0,
            stale: followed.some(id => live[id].stale)};
    }
    readonly property var bar: watching ? ambient() : null
    readonly property var ordered: {
        if (!expanded || showingTable) return [];
        const ids = Object.keys(slate).filter(id => !league || id.startsWith(league + ":"))
            .sort((a,b) => (slate[a].start - slate[b].start) || a.localeCompare(b));
        return scope === "following" ? Following.selectRows(ids, slate, favorites, model.watches, model.followedLeagues)
            : Following.favoritesFirst(ids, slate, favorites);
    }
    // Apply filters before paging. A live game on a large college slate
    // should still be reachable on page one of Live.
    readonly property var filtered: ordered.filter(id => {
        const row = slate[id];
        if (!row || (teamFilter && row.a !== teamFilter && row.b !== teamFilter)) return false;
        if (filter === "live") return !masked(id) && !row.stale && row.live;
        return filter !== "favorites" || favorites.includes(row.a) || favorites.includes(row.b);
    })
    readonly property int startIndex: Math.min(offset, Math.floor(Math.max(0, filtered.length - 1) / 96) * 96)
    readonly property var board: !expanded ? null : ({
        today, date, scope, selected, showingTable, offset: startIndex, total: filtered.length, filter, teamFilter,
        leagues: model.enabledLeagues.map(id => ({id, name: model.leagueName(id), table: tables.leagues.includes(id),
            state: statuses[id]?.state ?? "loading", followed: model.followedLeagues.includes(id)})),
        favorites: favorites.map(team), ticker: owner.daily.ticker, paused: owner.daily.tickerPaused,
        undo: !!latestEdit && latestEdit === model.undoAction ? latestEdit.message : "",
        games: filtered.slice(startIndex, startIndex + 96).filter(id => slate[id]).map(id => game(masked(id) ? Spoilers.matchup(slate[id]) : slate[id]))
    })

    function report() {
        if (!selected || !slate[selected] || !ordered.includes(selected)) return {};
        const row = slate[selected];
        const protectedGame = Identity.matchingKeys(selected, slate, radio.protectedGames, true).length > 0;
        if (protectedGame || (radio.spoilerMode && !revealed))
            return {game: game(Spoilers.matchup(row)), revealable: !protectedGame};
        const raw = feed.cache[row.league.toLowerCase() + ":" + row.gameDay]?.games?.find(g => g.id === selected);
        const lines = Details.normalizeLines(raw);
        const stats = Details.normalizeStats(raw);
        const situation = Details.normalizeSituation(raw);
        const odds = owner.profile?.settings.showOdds ? Details.normalizeOdds(raw) : null;
        const goals = (raw?.goalSummary?.goals ?? []).slice(0, 32)
            .map(g => [g.periodLabel, g.time, g.scorer].filter(Boolean).join(" · "));
        const leaders = [];
        for (const key of ["points", "rebounds", "assists"])
            for (const entry of (raw?.[key + "Leaders"] ?? []).slice(0, 6))
                leaders.push(entry.name + " · " + entry[key] + " " + key);
        return {game: game(row), revealed: radio.spoilerMode && revealed,
            liveDetail: row.stale ? "" : row.liveDetail || situation?.lastPlay || "",
            listen: !date && !row.stale && row.live && radio.reportToday(selected).feeds.some(Discovery.usable),
            odds: odds ? [odds.provider, odds.details, odds.overUnder != null ? "O/U " + odds.overUnder : ""].filter(Boolean).join(" · ") : "",
            periods: lines?.away.map((v,i) => [v.period, v.value, lines.home[i].value]) ?? [],
            stats: stats?.away.map((v,i) => [v.label, v.value, stats.home[i]?.value ?? "–"]) ?? [],
            notes: goals.concat(leaders)};
    }
    readonly property var detail: expanded ? report() : null
    readonly property var standings: {
        if (!expanded || !showingTable) return null;
        if (!tableId) return {hidden: hiddenTable, groups: []};
        const table = tables.table(tableId);
        const columns = Table.columnsForLeague(tableId);
        return {message: table.message, stale: table.stale, columns: columns.map(c => c.label),
            groups: table.groups.map(group => ({label: group.label, rows: group.rows.filter(r => r.team).map(r =>
                ({team: team(r.team.id), metrics: columns.map(c => Table.metricValue(r, c.key))}))}))};
    }
    function pushBar() { if (watching) bridge.publish("bar", bar); }
    function pushBoard() { if (expanded) bridge.publish("board", board); }
    function pushDetail() { if (expanded) bridge.publish("report", detail); }
    function pushStandings() { if (expanded) bridge.publish("standings", standings ?? {}); }
    onBarChanged: Qt.callLater(pushBar)
    onBoardChanged: Qt.callLater(pushBoard)
    onDetailChanged: Qt.callLater(pushDetail)
    onStandingsChanged: Qt.callLater(pushStandings)
    onTableIdChanged: Qt.callLater(syncTable)
    function syncTable() {
        tables.release(panel);
        if (tableId) tables.load(tableId, false, panel);
    }
    onExpandedChanged: if (!expanded) {
        date = ""; scope = "following"; selected = ""; showingTable = false;
        latestEdit = null; offset = 0; picking = false; filter = "all"; teamFilter = "";
    }
    onSelectedChanged: revealed = false
    onFavoritesChanged: if (teamFilter && !favorites.includes(teamFilter)) teamFilter = ""
    onScopeChanged: if (scope !== "following" && !showingTable) teamFilter = ""
    onLeagueChanged: if (!league && !["following", "all"].includes(scope)) {
        scope = "following"; selected = ""; showingTable = false;
    }
    readonly property Connections protections: Connections {
        target: panel.expanded ? panel.radio : null
        function onSpoilerModeChanged() { panel.revealed = false; }
        function onProtectedGamesChanged() { panel.revealed = false; }
    }
    readonly property Connections requests: Connections {
        target: panel.bridge
        function onAction(name, args) { panel.dispatch(name, args); }
    }
    function dispatch(name, args) {
        if (!expanded || owner.quitting) return;
        const id = typeof args.id === "string" ? args.id : "";
        if (name === "filter" && ["all", "live", "favorites"].includes(args.filter)
                && (!id || (scope === "following" && favorites.includes(id)))) {
            filter = args.filter;
            teamFilter = id;
            offset = 0;
        } else if (name === "agenda") {
            calendar.browse(args);
        } else if (name === "loadAgenda") {
            calendar.load();
        } else if (name === "directory") {
            picking = args.active === true;
        } else if (name === "option" && alertKeys.includes(id) && typeof args.value === "boolean") {
            owner.daily.setOption(id, args.value);
        } else if (name === "spoilers" && typeof args.value === "boolean" && args.value !== radio.spoilerMode) {
            radio.toggleSpoilerMode();
        } else if (name === "enable" && model.leagues.some(l => l.id === id)) {
            model.setEnabled(id);
        } else if (name === "follow" && model.enabledLeagues.includes(id)) {
            model.followLeague(id);
        } else if (name === "move" && [1, -1].includes(args.step)) {
            if (model.followedLeagues.includes(id)) model.reorder(id, args.step, true);
            else if (favorites.includes(id)) edit(() => model.reorder(id, args.step));
        } else if (name === "view") {
            if (![...model.enabledLeagues, "following", "all"].includes(args.scope)) return;
            const key = args.date;
            if (key !== "" && (typeof key !== "string" || !/^\d{8}$/.test(key)
                || Qt.formatDate(model.dateFor(key), "yyyyMMdd") !== key
                || Math.abs(model.dateFor(key) - model.dateFor(today)) > 366 * 86400000)) return;
            selected = "";
            offset = 0;
            showingTable = args.table === true && tables.leagues.includes(args.scope);
            scope = args.scope;
            date = !key || key === today ? "" : key;
        } else if (name === "page" && [1,-1].includes(args.step)) {
            offset = Math.max(0, Math.min(filtered.length - 1, startIndex + 96 * args.step));
        } else if (name === "detail" && (!id || ordered.includes(id))) {
            selected = id;
        } else if (name === "reveal" && id && selected === id && radio.spoilerMode && !detail.game?.stale
                   && (detail.revealable || revealed)) {
            revealed = !revealed;
        } else if (name === "watch" && id && ordered.includes(id) && !masked(id)) {
            edit(() => model.watch(id, slate[id]));
        } else if (name === "favorite" && (favorites.includes(id) || Object.prototype.hasOwnProperty.call(model.teams, id))) {
            edit(() => model.favorite(id));
        } else if (name === "undo" && latestEdit && latestEdit === model.undoAction) {
            model.undoLast();
        } else if (name === "refresh") {
            if (tableId) tables.load(tableId, true, panel);
            else if (!showingTable) feed.refreshPanel(date, league);
        } else if (name === "badges" && typeof args.ids === "object" && Number.isInteger(args.ids?.length) && args.ids.length <= 8) {
            const marks = {};
            for (const key of Array.from(args.ids))
                if (typeof key === "string" && /^[a-z0-9.-]+:\d{1,8}$/.test(key))
                    marks[key] = bridge.badge(key);
            bridge.publish("marks", marks);
        } else if (name === "ticker") owner.daily.setOption("ticker", !owner.daily.ticker);
        else if (name === "pauseTicker") owner.daily.setOption("tickerPaused", !owner.daily.tickerPaused);
        else if (name === "listen" && selected === id && detail.listen && !owner.overlay) {
            if (radio.reportToday(id).feeds.length > 1) {
                owner.restoreMain();
                if (owner.compact) owner.switchSize(false);
            }
            radio.listenOnAir(id);
        } else if (["game", "team", "settings", "alerts", "calendar"].includes(name)) {
            owner.restoreMain();
            if (owner.overlay || owner.clipOpen || owner.dvr.pending === "freeze") return;
            if (owner.compact) owner.switchSize(false);
            if (name === "game" && id && ordered.includes(id)) owner.openLiveGame(id, slate[id].gameDay, true);
            if (name === "team" && model.teams[id]) owner.openTeam(id);
            if (name === "settings") owner.overlay = "Following";
            if (name === "alerts") owner.overlay = "Daily";
            if (name === "calendar") owner.overlay = "Calendar";
        }
    }
    function edit(change) {
        const before = model.undoAction;
        change();
        if (before !== model.undoAction) latestEdit = model.undoAction;
    }
}
