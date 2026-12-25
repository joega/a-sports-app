// Export only the public fields used by tools/radio_audit.py. Exercise the
// same alias normalization and game-specific side matching as the app.
import {readFileSync} from 'node:fs';
import {runInContext} from 'node:vm';
import {load} from './qml-library.mjs';

const library = path => load(new URL(path, import.meta.url));
const catalog = JSON.parse(readFileSync(new URL('../../audio/stations.json', import.meta.url)));
const stations = catalog.map(row => row.id);
const radio = library('../../ui/BroadcastStations.js');
const {teams, aliases} = runInContext('({teams, aliases})', radio);
const leagues = library('../providers/LeagueCatalog.js').listLeagues();
const nhl = library('../providers/NhlTeamCatalog.js');
const espn = library('../providers/EspnTeamCatalog.js');
const picker = {};
for (const {id} of leagues) {
    const rows = id === 'nhl' ? nhl.listTeams() : espn.listTeams(id);
    picker[id] = Object.fromEntries(rows.map(row => [row.id, row.abbreviation]));
}

const broken = [];
for (const [key, station] of Object.entries(aliases)) {
    if (!stations.includes(station) || radio.listed([key], stations) !== station)
        broken.push('alias ' + key);
}

const dated = [];
const seen = new Set();
function schedule(league, rows) {
    if (!Object.keys(rows).length)
        broken.push('empty schedule ' + league);
    for (const [id, [away, home, utc, first, second]] of Object.entries(rows)) {
        const game = {id, league: league.toUpperCase(), a: league + ':' + away,
            b: league + ':' + home, start: Date.parse(utc)};
        // NHL rows carry both labels. NBA rows carry Toronto's label,
        // and college rows carry the listing team followed by its label.
        const owner = league === 'nba' ? 28 : first;
        const ownerSide = away === owner ? 'away' : 'home';
        const expected = league === 'nhl' ? {away: first, home: second}
            : {[ownerSide]: league === 'nba' ? first : second};
        if (!id.startsWith(league + ':') || !/^\d+$/.test(id.slice(league.length + 1))
                || seen.has(id) || away === home
                || ![away, home].every(team => Number.isInteger(team) && team > 0
                    && (league.includes('college') || picker[league][league + ':' + team]))
                || (league !== 'nhl' && ![away, home].includes(owner))
                || !Object.values(expected).some(Boolean) || !Number.isFinite(game.start)
                || Object.keys(radio.assignments({...game, start: game.start + 60000}, [])).length) {
            broken.push('game ' + id);
            continue;
        }
        seen.add(id);
        const actual = radio.assignments(game, []);
        for (const [side, label] of Object.entries(expected)) {
            if (!label) continue;
            const listing = actual[side];
            const team = side === 'away' ? game.a : game.b;
            if (listing?.labels.length !== 1 || listing.labels[0] !== label) {
                broken.push('listing ' + id + ' ' + side);
                continue;
            }
            const station = radio.listed(radio.stationLabels(game, side, listing), stations);
            // These published alternates intentionally prevent a flagship fallback.
            const alternate = league.includes('college')
                && ['KTLK (103.5FM & AM 1130)', 'Bloomberg 99.1'].includes(label);
            if (!station && !alternate)
                broken.push('station ' + id + ' ' + side);
            dated.push({team, utc, bundled: !!station});
        }
    }
}
schedule('nhl', runInContext('assignments', radio.Nhl));
schedule('nhl', runInContext('schedule', radio.Nhl.Schedule));
schedule('nba', runInContext('schedule', radio.Raptors));
schedule('mens-college-basketball', runInContext('schedule', radio.College));

console.log(JSON.stringify({teams, picker, aliases: Object.keys(aliases).length, dated, broken}));
