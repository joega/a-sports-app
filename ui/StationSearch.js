.pragma library
.import "BroadcastStations.js" as Broadcasts
.import "BroadcastDiscovery.js" as Discovery

// Match Yakker's picker across fields, regardless of word order.
const countries = {US: "United States USA", CA: "Canada", GB: "United Kingdom UK England", IE: "Ireland"};

function teamsByStation(teams) {
    const result = {};
    for (const id of Object.keys(teams)) {
        const station = Broadcasts.usualStation(id);
        if (!station)
            continue;
        if (!result[station])
            result[station] = [];
        result[station].push(id);
    }
    return result;
}

function words(text) {
    return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f.]/g, "").split(/[^a-z0-9]+/).filter(Boolean);
}

function matchesTeam(team, terms) {
    const name = words(team.name);
    const code = (team.code || "").toLowerCase();
    const league = (team.league || "").toLowerCase();
    // A city alone stays a station search. Require a nickname or an exact
    // code and keep every qualifier on the same team, even at shared stations.
    const nickname = name.filter(word => !["fc", "sc", "cf"].includes(word)).pop();
    const matchesWord = (term, word) => term === word || (term.length >= 3 && word.startsWith(term));
    return !!nickname && terms.some(term => term === code || matchesWord(term, nickname))
        && terms.every(term => term === code || term === league || name.some(word => matchesWord(term, word)));
}

function teamMatches(teams, usual, query, onAir = []) {
    const terms = words(query);
    const result = {};
    if (!terms.length)
        return result;
    function add(station, id, listed) {
        const team = teams[id];
        if (team && matchesTeam(team, terms) && !result[station])
            result[station] = listed ? qsTr("%1 · Listed").arg(team.name) : qsTr("%1 · Usual station").arg(team.name);
    }
    // Only public, side-specific listings can supplement the usual mappings.
    for (const {game, feeds} of onAir) {
        if (!Discovery.live(game))
            continue;
        for (const feed of feeds) {
            if (Discovery.usable(feed) && ["Game listing", "Club schedule", "MLB listing", "Team listing"].includes(feed.reason)
                    && ["home", "away"].includes(feed.side))
                add(feed.station, feed.side === "home" ? game.b : game.a, true);
        }
    }
    for (const [station, ids] of Object.entries(usual))
        for (const id of ids)
            add(station, id, false);
    return result;
}

function normalize(text) {
    return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

function stationText(s) {
    // Only the public part of a station's website belongs in search.
    return normalize([s.name, s.call, s.city, s.country, countries[(s.country || "").toUpperCase()],
        s.category, s.website?.split(/[?#]/)[0]].join(" "));
}

function indexStations(stations) {
    const index = {};
    for (const id of Object.keys(stations))
        index[id] = stationText(stations[id]);
    return index;
}

function matches(stations, ids, filter, query, favorites = [], favoritesOnly = false, teamHits = {}, index = null) {
    const terms = normalize(query).split(/\s+/).filter(Boolean);
    const first = [], rest = [];
    for (const id of ids) {
        const s = stations[id];
        if (!s || (filter !== "All" && s.category !== filter.toLowerCase()))
            continue;
        if (terms.length && !teamHits[id]) {
            const detail = index?.[id] ?? stationText(s);
            if (!terms.every(term => detail.includes(term)))
                continue;
        }
        if (favorites.includes(id))
            first.push(id);
        else if (!favoritesOnly)
            rest.push(id);
    }
    return first.concat(rest);
}

// Use the same public slate and resolver as On Air, regardless of the day
// selected on Scores. Do not imply that a preset is a station assignment.
function todaysGames(radio, station) {
    if (!radio.showContext)
        return [];
    const entries = [];
    for (const game of Object.values(radio.liveRows)) {
        if (game.masked || game.stale || game.state === "Partial" || (!game.live && game.status !== "scheduled"))
            continue;
        const feed = radio.reportToday(game.id).feeds.find(f => f.station === station && Discovery.usable(f)
            && ["Game listing", "Club schedule", "MLB listing", "Team listing", "Team radio"].includes(f.reason));
        if (feed)
            entries.push({game, feed});
    }
    return entries.sort((a, b) => Number(!!b.game.live) - Number(!!a.game.live) || a.game.start - b.game.start);
}
