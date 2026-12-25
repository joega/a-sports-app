.pragma library

// Reviewed 2026-12-24. Each school's radio field is specific to that game.
// Away, home, UTC tipoff, school publishing the listing, station.
// Keep unavailable alternates so a usual outlet cannot replace them.
const schedule = {
    // https://gophersports.com/sports/mens-basketball/schedule
    "mens-college-basketball:401916312": [2636, 135, "2026-12-30T01:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921899": [135, 77, "2027-01-04T00:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921905": [213, 135, "2027-01-07T01:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921838": [135, 275, "2027-01-09T17:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921914": [135, 130, "2027-01-12T23:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921925": [2509, 135, "2027-01-17T19:00Z", 135, "KTLK (103.5FM & AM 1130)"],
    "mens-college-basketball:401921787": [84, 135, "2027-01-21T01:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921937": [135, 164, "2027-01-23T17:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921940": [264, 135, "2027-01-27T02:00Z", 135, "KTLK (103.5FM & AM 1130)"],
    "mens-college-basketball:401921864": [275, 135, "2027-01-31T18:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921960": [135, 30, "2027-02-06T21:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921964": [135, 26, "2027-02-10T03:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921971": [2483, 135, "2027-02-13T19:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921977": [130, 135, "2027-02-17T01:00Z", 135, "KTLK (103.5FM & AM 1130)"],
    "mens-college-basketball:401921988": [77, 135, "2027-02-21T19:00Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921993": [135, 120, "2027-02-24T23:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401921998": [135, 2294, "2027-02-27T19:00Z", 135, "KTLK (103.5FM & AM 1130)"],
    "mens-college-basketball:401922010": [194, 135, "2027-03-05T01:30Z", 135, "KFAN FM 100.3"],
    "mens-college-basketball:401922015": [135, 158, "2027-03-08T00:00Z", 135, "KFAN FM 100.3"],
    // https://guhoyas.com/sports/mens-basketball/schedule
    "mens-college-basketball:401920579": [2752, 46, "2026-12-31T01:00Z", 46, "Team 980"],
    "mens-college-basketball:401920588": [222, 46, "2027-01-03T17:00Z", 46, "Team 980"],
    "mens-college-basketball:401920592": [46, 2599, "2027-01-07T00:00Z", 46, "Team 980"],
    "mens-college-basketball:401920596": [156, 46, "2027-01-09T17:00Z", 46, "Team 980"],
    "mens-college-basketball:401920604": [46, 2550, "2027-01-16T01:00Z", 46, "Team 980"],
    "mens-college-basketball:401920609": [46, 2086, "2027-01-18T23:30Z", 46, "Team 980"],
    "mens-college-basketball:401920617": [2507, 46, "2027-01-23T23:00Z", 46, "Team 980"],
    "mens-college-basketball:401920619": [41, 46, "2027-01-27T01:00Z", 46, "Bloomberg 99.1"],
    "mens-college-basketball:401920626": [46, 156, "2027-01-30T20:30Z", 46, "Team 980"],
    "mens-college-basketball:401920633": [305, 46, "2027-02-04T01:30Z", 46, "Team 980"],
    "mens-college-basketball:401920634": [46, 269, "2027-02-06T18:30Z", 46, "Team 980"],
    "mens-college-basketball:401920639": [46, 2752, "2027-02-10T00:00Z", 46, "106.7 The Fan"],
    "mens-college-basketball:401920644": [2086, 46, "2027-02-13T17:00Z", 46, "Bloomberg 99.1"],
    "mens-college-basketball:401920649": [46, 305, "2027-02-17T02:00Z", 46, "Team 980"],
    "mens-college-basketball:401920658": [2599, 46, "2027-02-20T18:00Z", 46, "Team 980"],
    "mens-college-basketball:401920659": [46, 2507, "2027-02-24T01:00Z", 46, "Team 980"],
    "mens-college-basketball:401920669": [269, 46, "2027-03-02T23:30Z", 46, "Team 980"],
    "mens-college-basketball:401920676": [46, 222, "2027-03-06T17:30Z", 46, "Team 980"],
    // https://cubuffs.com/sports/mens-basketball/schedule
    "mens-college-basketball:401909770": [2172, 38, "2026-12-30T01:00Z", 38, "KOA 850 AM & 94.1 FM"],
    "mens-college-basketball:401922779": [66, 38, "2027-01-06T04:00Z", 38, "KOA 850 AM & 94.1 FM"],
    "mens-college-basketball:401922749": [9, 38, "2027-02-27T20:00Z", 38, "KOA 850 AM & 94.1 FM"],
    // https://uhcougars.com/sports/mens-basketball/schedule
    "mens-college-basketball:401925102": [357, 248, "2026-12-29T19:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922773": [2628, 248, "2027-01-03T01:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922778": [248, 2306, "2027-01-06T01:30Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922792": [248, 239, "2027-01-10T22:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922800": [66, 248, "2027-01-14T02:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922804": [248, 38, "2027-01-17T01:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922813": [2641, 248, "2027-01-20T00:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922818": [248, 9, "2027-01-24T01:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922695": [252, 248, "2027-01-30T19:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401920523": [2305, 248, "2027-02-02T02:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922716": [248, 2116, "2027-02-11T01:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922725": [254, 248, "2027-02-13T21:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401920525": [248, 2641, "2027-02-16T02:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922854": [197, 248, "2027-02-21T21:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922744": [38, 248, "2027-02-25T02:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922855": [248, 277, "2027-02-27T17:00Z", 248, "KPRC-AM"],
    "mens-college-basketball:401922756": [248, 2132, "2027-03-03T00:00Z", 248, "KPRC-AM"]
};

function lookup(game) {
    const row = schedule[game.id];
    const prefix = "mens-college-basketball:";
    if (!row || game.a !== prefix + row[0] || game.b !== prefix + row[1]
            || game.start !== Date.parse(row[2]))
        return {};
    return row[0] === row[3] ? {away: [row[4]]} : {home: [row[4]]};
}
