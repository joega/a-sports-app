import QtQuick
import "../scores"
import "Fixtures.js" as Data

// One scoreboard belongs to the session. Pages only read its current snapshot.
QtObject {
    id: catalog
    objectName: "liveCatalog"
    required property var profile
    required property bool polling
    signal message(string text)
    readonly property var stations: ({
            "weei-fm": Data.stations["weei-fm"],
            "wbz-fm": Data.stations["wbz-fm"]
        })
    readonly property var stationIds: Object.keys(stations)
    readonly property var featuredStations: stationIds
    function startingStation(view) {
        return "weei-fm";
    }

    // The catalog can restore selections without waiting for either provider.
    property var favoriteTeams: Array.from(profile?.settings.favoriteTeams ?? ["nhl:6", "mlb:2"])
    property var enabledLeagues: Array.from(profile?.settings.enabledLeagues ?? ["nhl", "mlb"])
    property var followedLeagues: Array.from(profile?.settings.followedLeagues ?? [])
    property var watches: profile?.settings.watchedGames ?? ({})
    property string pinned: profile?.settings.gameId ?? ""
    property string dateKey: ""
    readonly property LiveScores source: LiveScores {
        objectName: "scoreSource"
        enabled: catalog.polling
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
        dateKey = key === Qt.formatDate(new Date(), "yyyyMMdd") ? "" : key;
    }
    function save(patch) {
        if (profile && !profile.save(patch))
            message(profile.error);
    }
    function toggle(items, id) {
        return items.includes(id) ? items.filter(item => item !== id) : items.concat([id]);
    }
    function setEnabled(id) {
        enabledLeagues = toggle(enabledLeagues, id);
        save({
            enabledLeagues
        });
    }
    function followLeague(id) {
        followedLeagues = toggle(followedLeagues, id);
        save({
            followedLeagues
        });
    }
    function favorite(id) {
        favoriteTeams = toggle(favoriteTeams, id);
        save({
            favoriteTeams
        });
    }
    function reorder(id, step) {
        const from = favoriteTeams.indexOf(id);
        if (from < 0 || from + step < 0 || from + step >= favoriteTeams.length)
            return;
        const copy = favoriteTeams.slice();
        copy.splice(from, 1);
        copy.splice(from + step, 0, id);
        favoriteTeams = copy;
        save({
            favoriteTeams
        });
    }
    function feature(id) {
        pinned = id;
        save({
            gameId: id || "auto"
        });
    }
    function prune(now) {
        const keep = {};
        for (let id of Object.keys(watches))
            if (watches[id] > now)
                keep[id] = watches[id];
        if (Object.keys(keep).length !== Object.keys(watches).length) {
            watches = keep;
            save({
                watchedGames: keep
            });
        }
    }
    Component.onCompleted: prune(Date.now())
    readonly property Timer expiration: Timer {
        running: Object.keys(catalog.watches).length > 0
        repeat: true
        interval: 60000
        onTriggered: catalog.prune(Date.now())
    }
    function watch(id) {
        const game = games[id];
        if (!game)
            return;
        const copy = Object.assign({}, watches);
        if (copy[id])
            delete copy[id];
        else {
            if (Object.keys(copy).length >= 32) {
                message("Unwatch another game first. You can watch up to 32 games.");
                return;
            }
            // Keep the game available for late finishes and corrections.
            copy[id] = Math.max(Date.now(), game.start || 0) + 24 * 3600000;
        }
        watches = copy;
        save({
            watchedGames: copy
        });
    }

    readonly property var teams: {
        const result = {};
        for (const t of source.teamCatalog)
            result[t.id] = team(t, true);
        for (const game of source.games) {
            for (const t of [game.awayTeam, game.homeTeam])
                if (!result[t.id])
                    result[t.id] = team(t);
        }
        return result;
    }
    function team(t, known = false) {
        const art = {
            "nhl:6": "bru",
            "nhl:10": "tor",
            "mlb:2": "bos",
            "mlb:10": "nyy",
            "mlb:16": "chc",
            "mlb:24": "stl",
            "mlb:25": "sd",
            "mlb:19": "lad"
        };
        return {
            id: t.id,
            league: t.league,
            name: t.name || t.shortName || t.abbreviation || t.id,
            code: t.abbreviation || t.shortName || "–",
            art: art[t.id] || (known && t.league === "nhl" ? "nhl-" + t.providerTeamId : ""),
            color: t.primaryColor || "#204568"
        };
    }
    function health(id) {
        return source.statusByLeague[id] || {
            state: "loading",
            updatedAt: 0
        };
    }
    function status(id) {
        const h = health(id);
        const name = id.toUpperCase();
        const time = h.updatedAt ? Qt.formatDateTime(new Date(h.updatedAt), "MMM d h:mm AP") : "";
        if (h.state === "fresh")
            return name + "  ·  " + time;
        if (h.state === "loading")
            return name + "  ·  Loading…";
        const state = h.state === "paused" ? "Paused" : time ? "Stale" : "Unavailable";
        return name + "  ·  " + state + (time ? "  " + time : "");
    }
    readonly property string summary: enabledLeagues.map(id => status(id)).join("     /     ") || "No leagues enabled"
    readonly property bool waiting: enabledLeagues.some(id => health(id).state === "loading")
    readonly property bool unavailable: enabledLeagues.some(id => !["loading", "fresh"].includes(health(id).state))
    readonly property string emptyTitle: !enabledLeagues.length ? "Choose a league" : waiting ? "Checking scores…" : unavailable && !allGames.length ? "Scores unavailable" : allGames.length ? "No followed games " + (dateKey ? "on this date" : "today") : "No games scheduled"

    function row(g) {
        const start = Date.parse(g.startTime) || 0;
        const live = ["live", "intermission"].includes(g.status);
        const finished = g.status === "final";
        const detail = g.status === "scheduled" ? (start ? Qt.formatTime(new Date(start), "h:mm AP") : "Time TBD") : live ? [g.periodLabel || g.statusDetail, g.clock].filter(Boolean).join("  ") || "Live" : ({
                postponed: "Postponed",
                canceled: "Canceled",
                "final": "Final"
            })[g.status] || g.statusDetail || "Pending";
        const score = (live || finished) && Number.isFinite(g.awayScore) && Number.isFinite(g.homeScore) ? g.awayScore + " – " + g.homeScore : "";
        const stale = health(g.league).state !== "fresh";
        const a = g.awayTeam.id, b = g.homeTeam.id;
        return {
            id: g.id,
            a,
            b,
            start,
            league: g.league.toUpperCase(),
            live,
            finished,
            stale,
            score,
            detail,
            status: g.status,
            state: stale ? "Stale" : detail,
            venue: g.venue || "",
            tv: (g.broadcasts || []).join(", "),
            scene: g.league === "nhl" ? "arena" : /fenway park/i.test(g.venue || "") ? "fenway" : "neutral"
        };
    }
    readonly property var games: {
        const result = {};
        for (const g of source.games)
            if (enabledLeagues.includes(g.league))
                result[g.id] = row(g);
        return result;
    }
    readonly property var allGames: Object.keys(games).sort((a, b) => games[a].start - games[b].start)
    function rank(g) {
        const idx = favoriteTeams.findIndex(id => id === g.a || id === g.b);
        return idx >= 0 ? idx : watches[g.id] ? favoriteTeams.length : favoriteTeams.length + 1;
    }
    function priority(g) {
        return g.live ? 0 : g.status === "scheduled" ? 1 : g.finished ? 2 : 3;
    }
    readonly property var following: allGames.filter(id => {
        const g = games[id];
        return watches[id] || followedLeagues.includes(g.league.toLowerCase()) || favoriteTeams.includes(g.a) || favoriteTeams.includes(g.b);
    }).sort((x, y) => {
        const a = games[x], b = games[y];
        return priority(a) - priority(b) || rank(a) - rank(b) || a.start - b.start;
    })
    readonly property string selected: games[pinned] ? pinned : following[0] || ""
    readonly property var empty: ({
            a: "",
            b: "",
            league: "",
            scene: "boston",
            score: "",
            detail: "",
            time: "",
            venue: "",
            tv: ""
        })
}
