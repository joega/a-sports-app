.import "DateModel.js" as Dates
.import "GameModel.js" as Games

// Adapted from Sportray CalendarCachePolicy and FavoriteAgenda. Keep per-team
// windows so switching between favorites and an individual team shares work.
var MAX_WINDOWS = 64;
var MAX_FAVORITES = 32;
var MAX_AGE = 7 * 86400000;

function key(id, startDate) { return id + "/" + startDate; }

function put(cache, item) {
    const next = Object.assign({}, cache);
    const id = key(item.id, item.startDate);
    delete next[id];
    next[id] = item;
    if (Object.keys(next).length > MAX_WINDOWS)
        delete next[Object.keys(next)[0]];
    return next;
}

function dates(start, end) {
    const result = [];
    for (let date = start; date && date <= end && result.length < 35; date = Dates.addDays(date, 1))
        result.push(date);
    return result;
}

// A viewer-local day can include games from an adjacent provider month.
function covered(plan, complete) {
    return dates(plan.startDate, plan.endDate).filter(date => {
        if (plan.leagueId === "mlb")
            return complete.includes("mlb-range");
        if (plan.leagueId !== "nhl")
            return false;
        return [-1, 0, 1].every(delta => complete.includes(Dates.addDays(date, delta).slice(0, 7)));
    });
}

function progress(game) {
    if (game.status === "final") return 2;
    return game.status === "live" || game.status === "intermission" ? 1 : 0;
}

function merge(records) {
    const byId = new Map();
    for (const item of records) {
        for (const game of item?.games ?? []) {
            const old = byId.get(game.id);
            if (!old || progress(game) > progress(old.game)
                    || (progress(game) === progress(old.game) && item.updated >= old.updated))
                byId.set(game.id, {game, updated: item.updated});
        }
    }
    return Array.from(byId.values()).map(row => row.game).sort((a, b) =>
        a.dateKey.localeCompare(b.dateKey) || Number(b.timeKnown) - Number(a.timeKnown)
        || (a.timeKnown ? a.startTime.localeCompare(b.startTime) : 0) || a.id.localeCompare(b.id));
}

// Persist normalized data only. Never replay URLs, transport plans, diagnostics
// or failed requests from disk. Bound UTF-8 size even for non-ASCII names.
function encode(cache, now) {
    const rows = [];
    let room = 4 * 1024 * 1024 - 128;
    for (const item of Object.values(cache).reverse()) {
        if (!item.games || item.games.length > 256 || now - item.updated > MAX_AGE)
            continue;
        const {id, startDate, endDate, updated, games, covered, failed} = item;
        const value = JSON.stringify({id, startDate, endDate, updated, games, covered, failed});
        const cost = value.length + 2 * (value.match(/[^\x00-\x7f]/g) ?? []).length + 1;
        if (cost > room) continue;
        room -= cost;
        rows.unshift(value);
    }
    return '{"version":1,"rows":[' + rows.join(",") + ']}';
}

function restore(value, now, catalog, leagues) {
    if (!value || typeof value !== "string" || value.length > 4194304) return {};
    let data;
    try { data = JSON.parse(value); } catch (error) { return {}; }
    if (data?.version !== 1 || !Array.isArray(data.rows) || data.rows.length > MAX_WINDOWS)
        return {};
    let cache = {};
    for (const row of data.rows) {
        if (!row || typeof row.id !== "string" || !Dates.isDateKey(row.startDate)
                || !Number.isSafeInteger(row.updated) || row.updated > now || now - row.updated > MAX_AGE
                || !Array.isArray(row.games) || row.games.length > 256 || !Array.isArray(row.covered))
            continue;
        const team = catalog.find(t => t.id === row.id);
        const league = team ? team.league : row.id;
        if ((!team && !leagues.includes(league)) || row.endDate !== Dates.addDays(row.startDate, team ? 34 : 0))
            continue;
        const days = dates(row.startDate, row.endDate);
        if (row.covered.length > days.length || new Set(row.covered).size !== row.covered.length
                || !row.covered.every(d => days.includes(d))
                || (row.covered.length && (!team || !["nhl", "mlb"].includes(league))))
            continue;
        const games = [];
        for (const raw of row.games) {
            const game = Games.normalizeGame(raw);
            if (!game.isValid || game.league !== league || game.id !== raw.id
                    || !/^\d{1,32}$/.test(game.providerGameId) || game.status === "canceled"
                    || game.homeTeam?.league !== league || game.awayTeam?.league !== league
                    || ![game.homeTeam, game.awayTeam].every(t => /^\d{1,32}$/.test(t.providerTeamId))
                    || game.homeTeam.id === game.awayTeam.id || games.some(g => g.id === game.id)
                    || (team && team.id !== game.homeTeam.id && team.id !== game.awayTeam.id)
                    || !days.includes(raw.dateKey) || typeof raw.timeKnown !== "boolean"
                    || (raw.timeKnown && (!game.startTime || Dates.dateKeyFromTimestamp(game.startTime) !== raw.dateKey)))
                break;
            games.push(Object.assign(game, {dateKey: raw.dateKey, timeKnown: raw.timeKnown}));
        }
        if (games.length !== row.games.length) continue;
        cache = put(cache, {id: row.id, startDate: row.startDate, endDate: row.endDate,
            games, covered: row.covered, partial: row.covered.length !== days.length,
            updated: row.updated, checked: row.updated, failed: row.failed === true});
    }
    return cache;
}
