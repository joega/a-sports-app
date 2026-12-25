.pragma library
.import "NhlRadioSchedule.js" as Schedule

// Reviewed exceptions for teams that split radio rights.
// Match the NHL game ID, both teams and exact faceoff. A reschedule must not
// silently inherit the old station. A provider's own radio listing wins.
const assignments = {
    // NHL ID       away home   UTC faceoff             away radio         home radio
    "nhl:2026020400": [10, 6,  "2026-11-27T18:00Z", "TSN 1050",         ""],
    "nhl:2026020544": [10, 30, "2026-12-16T01:00Z", "TSN 1050",         "KFAN 100.3"],
    "nhl:2026020585": [15, 10, "2026-12-21T19:00Z", "106.7 The Fan",    "Sportsnet 590"],
    // Minnesota's Dec 22 game notes, p. 2. The 96.7 alternate rules out KFAN 100.3.
    // https://media.d3.nhle.com/image/private/t_document/prd/cgbdxpvobedsncyvd0rw.pdf#page=2
    "nhl:2026020608": [52, 30, "2026-12-27T00:00Z", "",                  "KFAN PLUS FM 96.7"],
    "nhl:2026020619": [54, 30, "2026-12-28T19:00Z", "",                  "KFAN FM 100.3"],
    "nhl:2026020654": [30, 5,  "2027-01-01T23:00Z", "KFAN FM 100.3",    ""],
    // https://www.nhl.com/capitals/team/practice (2026-12-24). The Dec 26
    // Columbus game shares its existing generated row in NhlRadioSchedule.js.
    "nhl:2026020622": [22, 15, "2026-12-29T00:00Z", "",                  "106.7 The Fan"]
};

function lookup(game) {
    const row = Schedule.entry(game.id) ?? assignments[game.id];
    if (!row || game.a !== "nhl:" + row[0] || game.b !== "nhl:" + row[1] || game.start !== Date.parse(row[2]))
        return {};
    return {away: row[3] ? [row[3]] : [], home: row[4] ? [row[4]] : []};
}
