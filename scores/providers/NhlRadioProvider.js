.pragma library

// The two club pages omit years and game IDs. Keep the reviewed season explicit.
// Only accept the spelling used by each club (especially the two New York teams).
const cbj = {
    url: "https://www.nhl.com/bluejackets/multimedia/broadcast-schedule",
    season: "2026-27 Schedule",
    header: "DATE|OPPONENT|TIME (ET)|TV|RADIO",
    team: "nhl:29",
    stations: {"97.1 FM": "WBNS-FM", "93.3 The Bus": "93.3 The Bus"},
    opponents: {
        Anaheim:24, Boston:6, Buffalo:7, Calgary:20, Carolina:12, Chicago:16, Colorado:21,
        Detroit:17, Edmonton:22, Florida:13, "Los Angeles":26, Minnesota:30, Montreal:8,
        Nashville:18, "New Jersey":1, "New York Islanders":2, "New York Rangers":3,
        Ottawa:9, Philadelphia:4, Pittsburgh:5, "San Jose":28, Seattle:55, "St. Louis":19,
        "Tampa Bay":14, Toronto:10, Utah:68, Vancouver:23, Vegas:54, Washington:15, Winnipeg:52
    }
};
const nyr = {
    url: "https://www.nhl.com/rangers/team/broadcast",
    season: "2026-27 regular season",
    header: "DATE|TIME (ET)|OPPONENT|WATCH|LISTEN",
    team: "nhl:3",
    stations: {"880 AM": "ESPN 880 AM", "1050 AM": "ESPN 1050 AM"},
    opponents: {
        Ducks:24, Bruins:6, Sabres:7, Hurricanes:12, Blackhawks:16, Avalanche:21, "Blue Jackets":29,
        Stars:25, "Red Wings":17, Panthers:13, Kings:26, Wild:30, Canadiens:8, Predators:18,
        Devils:1, Islanders:2, Senators:9, Flyers:4, Penguins:5, Sharks:28, Kraken:55, Blues:19,
        Lightning:14, "Maple Leafs":10, Mammoth:68, "Golden Knights":54, Capitals:15, Jets:52
    }
};

function source(club) {
    return club === "CBJ" ? cbj : club === "NYR" ? nyr : null;
}

function buildUrl(club) {
    return source(club)?.url ?? null;
}

function supports(club, dateKey) {
    if (!source(club) || typeof dateKey !== "string" || !/^\d{4}-\d\d-\d\d$/.test(dateKey)
            || dateKey < "2026-12-01" || dateKey > "2027-04-10") return false;
    const date = new Date(dateKey + "T00:00:00Z");
    return isFinite(date.getTime()) && date.toISOString().slice(0, 10) === dateKey;
}

function faceoff(day, time) {
    const date = /^([A-Za-z]+), (Dec|Jan|Feb|Mar|Apr)\. (\d{1,2})$/.exec(day);
    const clock = /^(1[0-2]|[1-9]):([0-5]\d) ?PM$/.exec(time);
    if (!date || !clock) return null;
    const month = ["Dec", "Jan", "Feb", "Mar", "Apr"].indexOf(date[2]);
    const local = new Date(Date.UTC(2026, 11 + month, Number(date[3]), Number(clock[1]) % 12 + 12, Number(clock[2])));
    if (local.getUTCDate() !== Number(date[3]) || local.getTime() >= Date.UTC(2027, 3, 11)
            || ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][local.getUTCDay()] !== date[1].slice(0, 3))
        return null;
    // Eastern afternoon/evening games in this window cross one DST boundary.
    return local.getTime() + (local.getTime() < Date.UTC(2027, 2, 14) ? 5 : 4) * 3600000;
}

function listing(config, cells) {
    const opponent = /^(@|vs\.?) (.+)$/.exec(cells[config === cbj ? 1 : 2]);
    const other = opponent && config.opponents[opponent[2]];
    const start = faceoff(cells[0], cells[config === cbj ? 2 : 1]);
    if (!Number.isInteger(other) || !start) return null;
    const away = opponent[1] === "@";
    const station = config.stations[cells[4]];
    return {a: away ? config.team : "nhl:" + other, b: away ? "nhl:" + other : config.team,
            start, station: typeof station === "string" ? station : ""};
}

// Recognize only the clubs' five-column markup. Never render HTML, follow links,
// or use text from the TV cell as a station. A duplicate faceoff is ambiguous.
function parsePage(club, html) {
    const config = source(club);
    if (!config || typeof html !== "string" || html.length > 262144 || !html.includes(config.season))
        return null;
    const tables = html.split("<table>", 14);
    if (tables.length > 13) return null;
    const byStart = {};
    let count = 0;
    for (let i = 1; i < tables.length; i++) {
        const end = tables[i].indexOf("</table>");
        if (end < 0) return null;
        const rows = tables[i].slice(0, end).split(/<tr(?: style="[^"]{0,80}")?>/, 102);
        if (rows.length > 101) return null;
        for (let j = 1; j < rows.length; j++) {
            const stop = rows[j].indexOf("</tr>");
            if (stop < 0 || stop > 4096 || ++count > 112) return null;
            const cells = rows[j].slice(0, stop).trim().split(/<\/t[dh]>\s*/);
            if (cells.length !== 6 || cells.pop() !== "") return null;
            for (let k = 0; k < cells.length; k++) {
                const cell = /^<t[dh]><div>(.*)<\/div>$/.exec(cells[k]);
                if (!cell) return null;
                cells[k] = cell[1].replace(/&nbsp;/g, " ").trim();
            }
            if (j === 1) {
                const header = cells.map(c => c.replace(/<\/?strong>/g, "").replace(/[^\x20-\x7e]/g, "").trim());
                if (header.join("|") !== config.header) return null;
                continue;
            }
            const row = listing(config, cells);
            if (row) byStart[row.start] = byStart[row.start] === undefined ? row : null;
        }
    }
    const rows = Object.values(byStart);
    return rows.length ? rows.filter(row => row?.station) : null;
}

function matchGames(club, listings, games) {
    const config = source(club);
    if (!config || !Array.isArray(listings) || listings.length > 112
            || !Array.isArray(games) || games.length > 256) return [];
    const stations = Object.values(config.stations);
    const result = [];
    for (const row of listings) {
        if (!row || !stations.includes(row.station)
                || (row.a !== config.team && row.b !== config.team)) continue;
        const matches = games.filter(g => g && g.a === row.a && g.b === row.b && g.start === row.start);
        if (matches.length !== 1) continue;
        const id = matches[0].id;
        if (typeof id !== "string" || !/^nhl:202602\d{4}$/.test(id)
                || games.some(g => g && g !== matches[0] && g.id === id)) continue;
        result.push({id, a: row.a, b: row.b, start: row.start,
                     radio: {away: row.a === config.team ? [row.station] : [],
                             home: row.b === config.team ? [row.station] : []}});
    }
    return result;
}
