.pragma library

// Team IDs are the canonical score IDs. Sources and exclusions are tracked in
// docs/radio-coverage.md. A flagship is a fallback, never a stream guarantee.
const teams = {
    "mlb:2": "weei-fm", "mlb:6": "wxyt-fm", "mlb:10": "wfan", "mlb:12": "kiro-am",
    "mlb:13": "krld-fm", "mlb:14": "sportsnet-590", "mlb:16": "wscr", "mlb:19": "klac",
    "mlb:22": "wip-fm", "mlb:23": "kdka-fm", "mlb:25": "kwfn-fm",
    "nfl:1": "wzgc-fm", "nfl:5": "wkrk-fm", "nfl:6": "krld-fm", "nfl:8": "wxyt-fm",
    "nfl:16": "kfan", "nfl:17": "wbz-fm", "nfl:19": "wfan", "nfl:21": "wip-fm", "nfl:26": "kiro-am",
    "nba:1": "wzgc-fm", "nba:2": "wbz-fm", "nba:4": "wscr", "nba:6": "krld-fm",
    "nba:8": "wxyt-fm", "nba:12": "klac", "nba:17": "wfan", "nba:18": "espn-new-york",
    "nhl:3": "espn-new-york", "nhl:6": "wbz-fm", "nhl:8": "tsn-690",
    "nhl:17": "wxyt-fm", "nhl:29": "wbns-fm", "nhl:30": "kfan",
    "usa.1:189": "wbz-fm", "usa.1:18418": "wzgc-fm",
    "college-football:194": "wbns-fm", "college-football:221": "kdka-fm",
    "mens-college-basketball:194": "wbns-fm", "mens-college-basketball:221": "kdka-fm"
};

// Match whole call signs and known provider spellings. Never use a city,
// a bare frequency, a TV label or a generic brand like "The Fan".
const aliases = {
    WEEI: "weei-fm", WEEIFM: "weei-fm", WEEI937: "weei-fm",
    WBZFM: "wbz-fm", "985THESPORTSHUB": "wbz-fm", WBZAM: "wbz-am",
    WFAN: "wfan", WFANFM: "wfan", WFANAM: "wfan", WFAN6601019FM: "wfan",
    WXYTFM: "wxyt-fm", "971FMTHETICKET": "wxyt-fm",
    WSCR: "wscr", "1043THESCORE": "wscr", KIRO: "kiro-am", KIROAM: "kiro-am",
    SN590: "sportsnet-590", CJCL: "sportsnet-590", SPORTSNET590: "sportsnet-590",
    SPORTSNET590THEFAN: "sportsnet-590", TSN1050: "tsn-1050", TSNRADIO1050: "tsn-1050",
    TSN690: "tsn-690", TSNRADIO690: "tsn-690", KWFN: "kwfn-fm", KWFNFM: "kwfn-fm",
    WIP: "wip-fm", WIPFM: "wip-fm", "94WIP": "wip-fm", WZGC: "wzgc-fm", WZGCFM: "wzgc-fm",
    KRLDFM: "krld-fm", KRLD1053THEFAN: "krld-fm", "1053THEFAN": "krld-fm",
    KDKAFM: "kdka-fm", SPORTSRADIO937KDKATHEFAN: "kdka-fm",
    WBNSFM: "wbns-fm", WKRKFM: "wkrk-fm", KKFNFM: "kkfn-fm", KLAC: "klac", AM570LASPORTS: "klac",
    KFAN: "kfan", KFAN1003: "kfan", "880ESPNNEWYORK": "espn-new-york", ESPNNEWYORK880: "espn-new-york",
    BBCRADIO5LIVE: "bbc-radio-5-live", BBC5LIVE: "bbc-radio-5-live",
    TALKSPORT: "talksport", TALKSPORT2: "talksport-2", OFFTHEBALL: "off-the-ball"
};

function listed(labels, available) {
    for (const label of labels || []) {
        const station = aliases[label.toUpperCase().replace(/[^A-Z0-9]/g, "")];
        if (available.includes(station))
            return station;
    }
    return "";
}

// Published UK radio rights cover the 2025/26 through 2028/29 seasons.
// Only infer a network in unambiguous standalone slots. Never guess which
// simultaneous match is on the primary station or assign a Saturday 3pm game.
function ukStation(game, slate) {
    const time = game.start;
    if (!time || time < Date.UTC(2025, 7) || time >= Date.UTC(2029, 5)
            || slate.some(g => g.id !== game.id && g.league === "ENG.1" && Math.abs(g.start - time) < 105 * 60000))
        return "";
    const year = new Date(time).getUTCFullYear();
    function change(month) {
        const last = new Date(Date.UTC(year, month, 31, 1));
        return last.getTime() - last.getUTCDay() * 86400000;
    }
    const kickoff = new Date(time + (time >= change(2) && time < change(9) ? 3600000 : 0));
    const day = kickoff.getUTCDay(), minute = kickoff.getUTCHours() * 60 + kickoff.getUTCMinutes();
    if ((day === 6 && minute === 750) || ([1, 5].includes(day) && minute >= 1170 && minute <= 1200))
        return "talksport";
    if ((day === 6 && minute === 1050) || (day === 0 && [840, 990].includes(minute)))
        return "bbc-radio-5-live";
    return "";
}

function choices(game, slate, schedule, available, favorites, prefs, override) {
    if (!game)
        return [];
    const result = [];
    function add(station, side, reason) {
        if (station && available.includes(station) && !result.some(row => row.station === station))
            result.push({station, side, reason});
    }
    add(override, "", "Saved for this game");
    if (result.length)
        return result;
    // A different provider can use a different ID for the same MLB game.
    // Require both sides and an exact start time to disambiguate doubleheaders.
    const exact = game.league === "MLB" && game.start ? schedule.filter(g =>
        g.a === game.a && g.b === game.b && g.start === game.start) : [];
    const listings = Object.assign({}, game.radio);
    if (exact.length === 1) {
        for (const side of ["home", "away", "national"]) {
            if (exact[0].radio?.[side]?.length)
                listings[side] = exact[0].radio[side];
        }
    }
    const sides = [{team: game.b, key: "home"}, {team: game.a, key: "away"}];
    const favorite = favorites.find(id => id === game.a || id === game.b);
    if (favorite === game.a)
        sides.reverse();
    for (const side of sides)
        add(prefs[side.team], side.key, "Saved for team");
    for (const side of sides)
        add(listed(listings?.[side.key], available), side.key, "Game listing");
    add(listed(listings?.national, available), "", "Game listing");
    for (const side of sides) {
        // An explicit assignment to a different station supersedes a flagship.
        if (listings?.[side.key]?.length || result.some(row => row.side === side.key))
            continue;
        const station = teams[side.team];
        if (!station)
            continue;
        // A shared flagship cannot be assumed to cover two simultaneous games.
        const clash = slate.some(g => g.id !== game.id && !g.finished
            && (g.live && game.live || g.start && game.start && Math.abs(g.start - game.start) < 2 * 3600000)
            && (teams[g.a] === station || teams[g.b] === station));
        if (!clash)
            add(station, side.key, "Team radio");
    }
    if (!result.length && game.league === "ENG.1" && !listings?.national?.length)
        add(ukStation(game, slate), "", "UK radio slot");
    return result;
}
