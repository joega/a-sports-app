.pragma library
.import "EspnTeamCatalog.js" as Catalog

// Only reviewed club schedules. Never follow links embedded in a schedule.
const clubs = {
    "nfl:3": "chicagobears", "nfl:5": "clevelandbrowns", "nfl:6": "dallascowboys", "nfl:14": "therams",
    "nfl:16": "vikings",
    "nfl:17": "patriots", "nfl:19": "giants", "nfl:20": "newyorkjets", "nfl:21": "philadelphiaeagles",
    "nfl:23": "steelers", "nfl:25": "49ers", "nfl:26": "seahawks", "nfl:27": "buccaneers",
    "nfl:33": "baltimoreravens"
};

function buildUrl(teamId) {
    const club = typeof teamId === "string" && clubs[teamId];
    return typeof club === "string" ? "https://www." + club + ".com/schedule/" : null;
}

function sources(league, a, b) {
    if (league !== "nfl" || a === b) return [];
    return [a, b].filter(id => buildUrl(id)).map(teamId => ({teamId, url:buildUrl(teamId)}));
}

// The club's JSON-LD startDate omits the UTC suffix. Verify it against the
// card's local clock and explicit offset, including games after midnight UTC.
function kickoff(card, utc) {
    const parts = / data-gametime="(\d\d)\/(\d\d)\/(20\d\d) ([01]\d|2[0-3]):([0-5]\d):([0-5]\d) -0([4-8]):00"/.exec(card);
    if (!parts) return null;
    const local = new Date(Date.UTC(+parts[3], +parts[1] - 1, +parts[2], +parts[4], +parts[5], +parts[6]));
    if (local.getUTCMonth() !== +parts[1] - 1 || local.getUTCDate() !== +parts[2]) return null;
    const start = local.getTime() + +parts[7] * 3600000;
    return new Date(start).toISOString().slice(0, 19) === utc ? start : null;
}

function parseCard(teamId, url, teams, card) {
    const marker = '<script type="application/ld+json">';
    const index = card.indexOf(marker);
    const end = card.indexOf("</script>", index);
    if (index < 0 || index > 32768 || end < 0 || end - index > 8192) return null;
    let event;
    try {
        event = JSON.parse(card.slice(index + marker.length, end));
    } catch (_) {
        return null;
    }
    if (event?.["@type"] !== "SportsEvent" || event.sport !== "Football"
            || event.eventStatus !== "https://schema.org/EventScheduled"
            || typeof event.url !== "string" || !event.url.startsWith(url + "#")) return null;
    const a = teams.find(team => team.name === event.awayTeam?.name)?.id;
    const b = teams.find(team => team.name === event.homeTeam?.name)?.id;
    const start = kickoff(card.slice(0, card.indexOf(">")), event.startDate);
    if (!a || !b || a === b || (a !== teamId && b !== teamId) || !start) return null;

    const body = card.slice(0, index);
    const radio = {home:[], away:[], national:[]};
    const network = /<span class="nfl-o-matchup-cards__media-radio--networks">([^<>]{1,200})<\/span>/.exec(body);
    if (network && body.indexOf("media-radio--networks") === body.lastIndexOf("media-radio--networks")) {
        const labels = network[1].split(/&bull;|•|\|/).map(label => label.trim());
        if (labels.length <= 8 && labels.every(label => /^[a-zñ0-9 .,'()+&/-]{1,80}$/i.test(label)
                && !/^(tbd|tba|none|n\/a)$/i.test(label)))
            radio[a === teamId ? "away" : "home"] = labels;
    }
    return {a, b, start, radio};
}

function parse(teamId, html) {
    const url = buildUrl(teamId);
    if (!url || typeof html !== "string" || html.length > 1048576) return null;
    const cards = html.split('<div class="nfl-o-matchup-cards ', 34);
    if (cards.length < 2 || cards.length > 33) return null;
    const teams = Catalog.listTeams("nfl");
    const byStart = {};
    for (let i = 1; i < cards.length; ++i) {
        if (!cards[i].startsWith('nfl-o-matchup-cards--pre-game"')) continue;
        const row = parseCard(teamId, url, teams, cards[i]);
        if (row) byStart[row.start] = byStart[row.start] === undefined ? row : null;
    }
    if (!Object.keys(byStart).length) return null;
    return Object.values(byStart).filter(row => row && (row.radio.home.length || row.radio.away.length));
}
