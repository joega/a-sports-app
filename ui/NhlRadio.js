.pragma library

// Reviewed exceptions for teams that split radio rights. See docs/phase11b/evidence.md.
// Match the NHL game ID, both teams and exact faceoff. A reschedule must not
// silently inherit the old station. A provider's own radio listing wins.
const assignments = {
    // NHL ID       away home   UTC faceoff             away radio         home radio
    "nhl:2026020400": [10, 6,  "2026-11-27T18:00Z", "TSN 1050",         ""],
    "nhl:2026020539": [3,  1,  "2026-12-16T00:00Z", "ESPN 880 AM",      ""],
    "nhl:2026020544": [10, 30, "2026-12-16T01:00Z", "TSN 1050",         "KFAN 100.3"],
    "nhl:2026020547": [3,  4,  "2026-12-17T00:30Z", "ESPN 1050 AM",     ""],
    "nhl:2026020561": [18, 3,  "2026-12-19T00:00Z", "",                 "ESPN 1050 AM"],
    "nhl:2026020582": [3,  2,  "2026-12-21T00:00Z", "ESPN 880 AM",      ""],
    "nhl:2026020585": [15, 10, "2026-12-21T19:00Z", "106.7 The Fan",    "Sportsnet 590"],
    "nhl:2026020592": [1,  3,  "2026-12-23T00:00Z", "",                 "ESPN 880 AM"],
    "nhl:2026020614": [3,  19, "2026-12-27T22:00Z", "ESPN 1050 AM",     ""],
    "nhl:2026020629": [17, 3,  "2026-12-30T00:00Z", "",                 "ESPN 880 AM"],
    "nhl:2026020649": [3,  25, "2027-01-01T02:00Z", "ESPN 1050 AM",     ""]
};

function lookup(game) {
    const row = assignments[game.id];
    if (!row || game.a !== "nhl:" + row[0] || game.b !== "nhl:" + row[1] || game.start !== Date.parse(row[2]))
        return {};
    return {away: row[3] ? [row[3]] : [], home: row[4] ? [row[4]] : []};
}
