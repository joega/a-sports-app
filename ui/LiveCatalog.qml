import QtQuick
import "../scores/model/GameTime.js" as GameTime
import "../scores"
import "../scores/model/FollowingGames.js" as Following
import "../scores/model/WatchPolicy.js" as WatchPolicy
import "../scores/providers/LeagueCatalog.js" as Leagues
import "../scores/model/GameOutcomePresentation.js" as Outcome
import "../scores/model/TransportOutcome.js" as Transport
import "Fixtures.js" as Data
import "TeamPlans.js" as Planner

// One scoreboard belongs to the session. Pages only read its current snapshot.
QtObject {
    id: catalog
    objectName: "liveCatalog"
    required property var profile
    required property bool polling
    signal message(string text)
    readonly property var stations: {
        // Keep Boston first for existing profiles and the initial pairing.
        const result = {"weei-fm": Data.stations["weei-fm"], "wbz-fm": Data.stations["wbz-fm"]};
        for (const entry of app.stationStore.entries) {
            const custom = entry.id.startsWith("custom-");
            const call = entry.subtitle?.split(" · ")[0] || "Custom stream";
            result[entry.id] = Object.assign({
                name: entry.name, call, city: entry.city || entry.country || "Custom", category: entry.category || "custom",
                country: entry.country || "", website: entry.website || "",
                location: [entry.city, entry.country].filter(Boolean).join("   ·   "),
                shortName: entry.name, art: entry.artwork?.split("/").pop() || "",
                backdrop: entry.artworkBackground || "#19283e", custom
            }, result[entry.id] || {});
        }
        return result;
    }
    readonly property var stationIds: Object.keys(stations)
    readonly property var featuredStations: ["weei-fm", "wbz-fm"]
    function startingStation(view) {
        return "weei-fm";
    }

    // The catalog can restore selections without waiting for either provider.
    readonly property var leagues: Leagues.listLeagues()
    function leagueName(id) {
        id = id.toLowerCase();
        return ({"college-football": "NCAAF", "mens-college-basketball": "NCAAM",
            "eng.1": "EPL", "usa.1": "MLS"})[id] || id.toUpperCase();
    }
    function selectDate(key) {
        dateKey = key === Qt.formatDate(new Date(), "yyyyMMdd") ? "" : key;
    }
    property var favoriteTeams: Array.from(profile?.settings.favoriteTeams ?? [])
    property var enabledLeagues: Array.from(profile?.settings.enabledLeagues ?? ["nhl", "mlb"])
    property var followedLeagues: Array.from(profile?.settings.followedLeagues ?? [])
    property var watches: profile?.settings.watchedGames ?? ({})
    property string pinned: profile?.settings.gameId ?? ""
    // Share only the last normal window height for this session.
    property var scoreboard: profile?.scoreboardSettings?.() ?? ({})
    readonly property var scorePins: scoreboard.pins ?? []
    function saveBoard(grid, pins) {
        const next = {grid, pins};
        if (profile && !profile.saveScoreboardSettings(next)) {
            message(qsTr("Could not save scoreboard preferences."));
            return false;
        }
        scoreboard = next;
        return true;
    }
    function toggleScorePin(id) {
        const next = toggle(scorePins, id);
        if (next.length > 32) {
            message(qsTr("Unpin a game or clear pins before adding more than 32 games."));
            return;
        }
        if (saveBoard(!!scoreboard.grid, next) && undoAction?.pins)
            undoAction = null;
    }
    function clearScorePins() {
        const pins = scorePins;
        if (pins.length && saveBoard(!!scoreboard.grid, []))
            remember({pins, message: qsTr("Game pins cleared")});
    }
    property int scoreWindowHeight: 460
    property int gridWindowHeight: 690
    property string dateKey: ""
    // Saving an unrelated preference should not restart the scheduler.
    readonly property string recordSelection: JSON.stringify(Object.keys(profile?.settings.teamRecordings ?? {}))
    readonly property var recordingData: Planner.project(source.teamFeed.slates, source.recordTeams)
    readonly property ScoresPanel shellScores: ScoresPanel { owner: app; model: catalog }
    readonly property LiveScores source: LiveScores {
        objectName: "scoreSource"
        enabled: catalog.polling
        keepLive: true
        recordTeams: JSON.parse(catalog.recordSelection)
        clubDemand: (app.session?.radio?.clubDemand ?? []).concat(catalog.recordingData?.demand ?? [])
        radioDemand: app.session?.radio?.listingDay ?? ""
        reminderRadioDay: app.session?.radio?.reminderDay ?? ""
        scheduleStorage: catalog.profile
        panelView: catalog.shellScores?.request ?? null
        windowViews: app.scoreWindows.map(view => ({date: view.dateKey, league: view.leagueFilter}))
        leagues: catalog.enabledLeagues
        dateKey: catalog.dateKey
    }
    readonly property string day: source.activeDate
    function dateFor(key) {
        return new Date(Number(key.slice(0, 4)), Number(key.slice(4, 6)) - 1, Number(key.slice(6, 8)), 12);
    }
    readonly property string dayLabel: !dateKey ? "Today" : Qt.formatDate(dateFor(day), "ddd, MMM d")
    function moveDay(offset) {
        if (!offset) {
            dateKey = "";
            return;
        }
        const date = dateFor(day);
        date.setDate(date.getDate() + offset);
        const key = Qt.formatDate(date, "yyyyMMdd");
        selectDate(key);
    }
    function save(patch) {
        if (!profile || profile.save(patch))
            return true;
        message(profile.error);
        return false;
    }
    function toggle(items, id) {
        return items.includes(id) ? items.filter(item => item !== id) : items.concat([id]);
    }
    function setEnabled(id) {
        const next = toggle(enabledLeagues, id);
        if (save({enabledLeagues: next}))
            enabledLeagues = next;
    }
    function followLeague(id) {
        const next = toggle(followedLeagues, id);
        if (save({followedLeagues: next}))
            followedLeagues = next;
    }
    // Keep only the last reversible edit. Restore just that item's position,
    // deadline and alert overrides so intervening profile writes survive.
    property var undoAction: null
    readonly property Timer undoExpiry: Timer {
        interval: 8000
        onTriggered: catalog.undoAction = null
    }
    function remember(action) {
        undoAction = Object.assign({expires: Date.now() + undoExpiry.interval}, action);
        undoExpiry.restart();
    }
    function undoLast() {
        const action = undoAction;
        undoAction = null;
        if (!action || Date.now() >= action.expires)
            return;
        if (action.pins) {
            saveBoard(!!scoreboard.grid, action.pins);
            return;
        }
        const id = action.id;
        if (action.watch) {
            const next = Object.assign({}, watches);
            if (action.deadline) {
                if (action.deadline <= Date.now() || !enabledLeagues.includes(id.split(":")[0]))
                    return;
                next[id] = action.deadline;
            } else {
                delete next[id];
            }
            const restored = WatchPolicy.normalizeWatches(next, Date.now(), Object.assign({}, games, liveGames));
            if (save({watchedGames: restored}))
                watches = restored;
            return;
        }
        const next = favoriteTeams.filter(item => item !== id);
        const patch = {favoriteTeams: next};
        if (action.index >= 0) {
            next.splice(action.index, 0, id);
            if (action.alerts)
                patch.teamAlerts = Object.assign({}, profile.settings.teamAlerts, {[id]: action.alerts});
        } else if (profile?.settings.teamAlerts?.[id]) {
            patch.teamAlerts = Object.assign({}, profile.settings.teamAlerts);
            delete patch.teamAlerts[id];
        }
        if (save(patch))
            favoriteTeams = next;
    }
    function favorite(id) {
        const index = favoriteTeams.indexOf(id);
        const alerts = profile?.settings.teamAlerts?.[id];
        const patch = {favoriteTeams: toggle(favoriteTeams, id)};
        if (index >= 0 && alerts) {
            patch.teamAlerts = Object.assign({}, profile.settings.teamAlerts);
            delete patch.teamAlerts[id];
        }
        if (save(patch)) {
            favoriteTeams = patch.favoriteTeams;
            remember({id, index, alerts, message: index >= 0 ? "Favorite removed" : "Favorite added"});
        }
    }
    function reorder(id, step, league = false) {
        const items = league ? followedLeagues : favoriteTeams;
        const from = items.indexOf(id);
        if (from < 0 || from + step < 0 || from + step >= items.length)
            return;
        const copy = items.slice();
        copy.splice(from, 1);
        copy.splice(from + step, 0, id);
        if (league) {
            if (save({followedLeagues: copy}))
                followedLeagues = copy;
        } else if (save({favoriteTeams: copy})) {
            favoriteTeams = copy;
            remember({id, index: from, message: "Favorite moved"});
        }
    }
    property bool followingLiveOnly: false
    property string followingFilter: ""
    readonly property var followingChoices: {
        // Derive choices from subscriptions so an empty day keeps its filter.
        const represented = new Set(followedLeagues);
        for (const id of favoriteTeams.concat(Object.keys(watches)))
            represented.add(id.split(":")[0]);
        return [""].concat(Array.from(represented), favoriteTeams)
            .filter(id => !id || enabledLeagues.includes(id.split(":")[0]));
    }
    onFollowingChoicesChanged: {
        if (!followingChoices.includes(followingFilter))
            followingFilter = "";
    }
    readonly property string followingTeam: followingFilter.includes(":") ? followingFilter : ""
    function filterLabel(id, shortName = false) {
        if (!id)
            return qsTr("All followed");
        if (!id.includes(":"))
            return leagueName(id);
        const team = teams[id];
        return (shortName && team?.code && team.code !== "–" ? team.code : team?.name || id)
            + "  ·  " + leagueName(id.split(":")[0]);
    }
    function feature(id) {
        if (id && (!following.includes(id) || !games[id]?.live || games[id].stale))
            followingLiveOnly = false;
        if (id && !following.includes(id))
            followingFilter = "";
        pinned = id;
        save({
            gameId: id || "auto"
        });
    }
    function prune(now) {
        const next = WatchPolicy.normalizeWatches(watches, now, dateKey ? Object.assign({}, games, liveGames) : games);
        if (next !== watches) {
            watches = next;
            save({watchedGames: next});
        }
    }
    function pruneWatches() {
        prune(Date.now());
    }
    Component.onCompleted: pruneWatches()
    onGamesChanged: Qt.callLater(pruneWatches)
    onLiveGamesChanged: if (dateKey) Qt.callLater(pruneWatches)
    readonly property Timer expiration: Timer {
        running: Object.keys(catalog.watches).length > 0
        repeat: true
        interval: 60000
        onTriggered: catalog.prune(Date.now())
    }
    function canWatch(id, game = games[id]) {
        return WatchPolicy.canWatch(game, watches);
    }
    function watch(id, game = games[id]) {
        if (!canWatch(id, game))
            return;
        const copy = Object.assign({}, watches);
        if (copy[id])
            delete copy[id];
        else
            copy[id] = Date.now() + WatchPolicy.HARD_MAX_AGE_MS;
        const deadline = watches[id];
        if (save({watchedGames: copy})) {
            watches = copy;
            remember({id, watch: true, deadline, message: deadline ? "Watch removed" : "Game watched"});
        }
    }

    // A changing clock or score doesn't change the built-in team directory.
    // Only publish a new lookup when the visible feeds add, remove or
    // correct a team that isn't already in that directory.
    readonly property var directoryTeams: {
        const result = {};
        for (const t of source.teamCatalog)
            result[t.id] = team(t);
        return result;
    }
    readonly property string additionalTeams: {
        const result = {};
        const known = directoryTeams;
        const slates = dateKey ? source.games.concat(source.liveGames) : source.games.slice();
        for (const date of source.extraDates)
            for (const league of enabledLeagues)
                slates.push(...(source.slates[league + ":" + date] ?? []));
        for (const game of slates) {
            for (const t of [game.awayTeam, game.homeTeam])
                if (!known[t.id] && !result[t.id])
                    result[t.id] = team(t);
        }
        return JSON.stringify(result);
    }
    readonly property var teams: additionalTeams === "{}" ? directoryTeams
        : Object.assign({}, directoryTeams, JSON.parse(additionalTeams))
    function team(t) {
        return {
            id: t.id,
            league: t.league,
            name: t.name || t.shortName || t.abbreviation || t.id,
            code: t.abbreviation || t.shortName || "–",
            color: t.primaryColor || "#204568"
        };
    }
    function health(id) {
        return source.statusByLeague[id] || {
            state: "loading",
            updatedAt: 0
        };
    }
    // Describe only the date and leagues in view. Keep transport details
    // private and leave all timing, cooldowns and retries to LiveScores.
    function recovery(ids, statuses, automatic = source.enabled, now = source.nowMs) {
        const rows = ids.map(id => statuses[id]).filter(row => row
            && row.state !== "fresh" && row.state !== "loading");
        if (!rows.length)
            return "";
        const code = rows[0].errorCode;
        const reason = rows.some(row => row.errorCode !== code) ? qsTr("Some scores could not be updated")
            : code === "partial-data" ? qsTr("The provider returned incomplete scores")
            : Transport.message(code);
        if (rows.some(row => row.refreshing))
            return reason + qsTr(" · Checking now…");
        if (!automatic)
            return reason;
        const due = Math.min(...rows.map(row => row.retryAt || 0));
        if (due <= now)
            return reason + qsTr(" · Retry queued");
        const next = new Date(due);
        const format = next.toDateString() === new Date(now).toDateString() ? "h:mm:ss AP" : "MMM d, h:mm AP";
        return qsTr("%1 · Next check %2").arg(reason).arg(Qt.formatDateTime(next, format));
    }
    function status(id, includeLeague = true) {
        const h = health(id);
        const prefix = includeLeague ? leagueName(id) + "  ·  " : "";
        const time = h.updatedAt ? Qt.formatDateTime(new Date(h.updatedAt), "MMM d h:mm AP") : "";
        if (h.state === "fresh")
            return prefix + time;
        if (h.state === "loading")
            return prefix + "Loading…";
        const state = h.errorCode === "partial-data" ? "Partial" : h.state === "paused" ? "Paused" : time ? "Stale" : "Unavailable";
        return prefix + state + (time ? "  " + time : "");
    }
    readonly property string summary: {
        if (enabledLeagues.length <= 2)
            return enabledLeagues.map(id => status(id)).join("     /     ") || "No leagues enabled";
        const missing = enabledLeagues.filter(id => health(id).state !== "fresh");
        return (enabledLeagues.length - missing.length) + " of " + enabledLeagues.length + " current"
            + (missing.length ? "  ·  " + missing.map(id => leagueName(id)).join(", ") + " pending or stale" : "");
    }
    readonly property bool waiting: enabledLeagues.some(id => health(id).state === "loading")
    readonly property bool unavailable: enabledLeagues.some(id => !["loading", "fresh"].includes(health(id).state))
    readonly property string emptyTitle: !enabledLeagues.length ? "Choose a league" : waiting ? "Checking scores…" : unavailable && !allGames.length ? "Scores unavailable" : allGames.length ? "No followed games " + (dateKey ? "on this date" : "today") : "No games scheduled"

    // Refresh indicators and retry deadlines update independently. Only
    // the date, stale state and partial-data warning affect game rows.
    function rowHealth(statuses) {
        const result = {};
        for (const [id, status] of Object.entries(statuses))
            result[id] = {date: status.date, state: status.state, errorCode: status.errorCode};
        return JSON.stringify(result);
    }
    readonly property string rowHealthKey: rowHealth(source.statusByLeague)
    readonly property string liveRowHealthKey: dateKey ? rowHealth(source.liveStatusByLeague) : rowHealthKey
    readonly property var rowStatuses: JSON.parse(rowHealthKey)
    readonly property var liveRowStatuses: dateKey ? JSON.parse(liveRowHealthKey) : rowStatuses
    function row(g, today = false, explicitStatus = null) {
        const start = Date.parse(g.startTime) || 0;
        const live = ["live", "intermission"].includes(g.status);
        const finished = g.status === "final";
        // Some soccer feeds put the same minute in both fields.
        const period = g.periodLabel || g.statusDetail;
        const detail = g.status === "scheduled" ? (g.timeKnown === false ? qsTr("Time TBD") : GameTime.format(start) || qsTr("Time TBD")) : live ? [period, period === g.clock ? "" : g.clock].filter(Boolean).join("  ") || "Live" : ({
                postponed: "Postponed",
                canceled: "Canceled",
                "final": "Final"
            })[g.status] || g.statusDetail || "Pending";
        const score = (live || finished) && Number.isFinite(g.awayScore) && Number.isFinite(g.homeScore) ? g.awayScore + " – " + g.homeScore : "";
        const status = explicitStatus ?? (today ? liveRowStatuses[g.league] : rowStatuses[g.league]);
        const stale = status?.state !== "fresh";
        const a = g.awayTeam.id, b = g.homeTeam.id;
        return {
            id: g.id,
            providerId: g.league + ":" + g.providerGameId,
            gameDay: status?.date ?? (today ? source.liveDay(g.league) : source.day(g.league)),
            a,
            b,
            start,
            league: g.league.toUpperCase(),
            live,
            liveDetail: live && !stale ? (g.liveDetail || "") : "",
            finished,
            result: finished && !stale ? Outcome.forTeam(g, a)?.shortLabel ?? "" : "",
            scoreSample: {id: g.id, league: g.league, providerGameId: g.providerGameId,
                status: g.status, isValid: g.isValid, awayScore: g.awayScore, homeScore: g.homeScore},
            stale,
            score,
            detail,
            status: g.status,
            state: status?.errorCode === "partial-data" ? "Partial" : stale ? "Stale" : detail,
            venue: g.venue || "",
            venueCity: g.venueCity || "",
            venueState: g.venueState || "",
            venueCountry: g.venueCountry || "",
            venueProvider: g.venueProvider,
            venueId: g.venueId,
            neutralSite: g.neutralSite,
            radio: g.radio,
            tv: (g.broadcasts || []).join(", ")
        };
    }
    readonly property var games: {
        const result = {};
        for (const g of source.games)
            if (enabledLeagues.includes(g.league))
                result[g.id] = row(g);
        return result;
    }
    readonly property var liveGames: {
        if (!dateKey)
            return games;
        const result = {};
        for (const g of source.liveGames)
            if (enabledLeagues.includes(g.league))
                result[g.id] = row(g, true);
        return result;
    }
    function agendaGameId(agenda) {
        const entry = agenda.game;
        return matchupId({id: entry.id, day: agenda.context.date, league: entry.league,
            origin: {away: entry.awayTeam.id, home: entry.homeTeam.id, start: entry.timeKnown ? Date.parse(entry.startTime) : 0}});
    }
    function matchupId(target) {
        if (games[target.id]?.gameDay === target.day)
            return target.id;
        if (target.league !== "mlb")
            return "";
        const slate = Object.values(games).filter(g => g.gameDay === target.day && g.league === "MLB");
        const sameId = slate.find(g => g.providerId === target.id);
        if (sameId)
            return sameId.id;
        const origin = target.origin;
        if (!origin?.start)
            return "";
        const matches = slate.filter(g => g.a === origin.away && g.b === origin.home && g.start === origin.start);
        return matches.length === 1 ? matches[0].id : "";
    }
    function gamesOn(date, statuses) {
        if (!date)
            return liveGames;
        const result = {};
        for (const league of enabledLeagues)
            for (const g of source.cache[league + ":" + date]?.games ?? [])
                result[g.id] = row(g, false, statuses[league]);
        return result;
    }
    readonly property var allGames: Object.keys(games).sort((a, b) => games[a].start - games[b].start)
    // Sportray orders favorites, individual watches and whole leagues without
    // duplicating a game when both teams are favorites. The hero independently
    // prioritizes live games and then the earliest scheduled favorite.
    readonly property var combined: Following.select(source.games, favoriteTeams,
        Object.keys(watches).map(gameId => ({gameId})), followedLeagues).map(game => game.id).filter(id => games[id])
    readonly property var following: !followingFilter ? combined : combined.filter(id =>
        followingTeam ? games[id].a === followingTeam || games[id].b === followingTeam
                      : id.startsWith(followingFilter + ":"))
    function selectGame(rows, visibleIds) {
        if (games[pinned] && ((!followingFilter && !followingLiveOnly) || visibleIds.includes(pinned)))
            return pinned;
        const available = visibleIds.filter(id => !!games[id]);
        const favorites = available.filter(id => favoriteTeams.includes(games[id].a) || favoriteTeams.includes(games[id].b));
        for (const ids of [favorites, available]) {
            // A protected game's status must not influence which game is featured.
            if (ids.some(id => rows[id]?.masked))
                return ids[0];
            const active = ids.find(id => games[id].live);
            if (active)
                return active;
            const next = ids.filter(id => games[id].status === "scheduled").sort((a,b) => games[a].start - games[b].start);
            if (next.length)
                return next[0];
        }
        return available[0] || "";
    }
    readonly property var empty: ({
            a: "",
            b: "",
            league: "",
            score: "",
            detail: "",
            time: "",
            venue: "",
            venueCity: "",
            venueState: "",
            venueCountry: "",
            tv: ""
        })
}
