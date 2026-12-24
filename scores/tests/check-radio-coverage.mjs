// Offline inventory. Run from any directory with Node. This checks station
// identities in the bundled catalog, never stream access or local settings.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInContext } from 'node:vm';
import { load } from './qml-library.mjs';

const catalog = JSON.parse(readFileSync(new URL('../../audio/stations.json', import.meta.url)));
const stations = catalog.map(row => row.id);
assert.equal(new Set(stations).size, stations.length, 'Duplicate station ID');
const radio = load(new URL('../../ui/BroadcastStations.js', import.meta.url));
const { teams, aliases } = runInContext('({teams, aliases})', radio);
const leagues = load(new URL('../providers/LeagueCatalog.js', import.meta.url)).listLeagues();
const nhl = load(new URL('../providers/NhlTeamCatalog.js', import.meta.url));
const espn = load(new URL('../providers/EspnTeamCatalog.js', import.meta.url));

for (const [key, station] of [...Object.entries(teams), ...Object.entries(aliases)])
    assert.ok(stations.includes(station), `Missing station ${station} for ${key}`);
for (const id of Object.keys(teams))
    assert.ok(leagues.some(league => id.startsWith(league.id + ':')), `Unknown league for ${id}`);

console.log(`${stations.length} stations, ${Object.keys(teams).length} usual team assignments\n`);
console.log('| League | Usual | In picker | Picker teams without a usual station |');
console.log('| --- | ---: | ---: | --- |');
for (const league of leagues) {
    const rows = league.id === 'nhl' ? nhl.listTeams() : espn.listTeams(league.id);
    const mapped = Object.keys(teams).filter(id => id.startsWith(league.id + ':'));
    // College teams can also enter the catalog through a live slate.
    if (!league.id.includes('college')) {
        for (const id of mapped)
            assert.ok(rows.some(row => row.id === id), `Unknown team ${id}`);
    }
    const gaps = rows.filter(row => !radio.usualStation(row.id));
    const missing = gaps.map(row => row.abbreviation).sort().join(' ');
    console.log(`| ${league.displayName} | ${mapped.length} | ${rows.length - gaps.length}/${rows.length} | ${missing || '—'} |`);
}

// A dated split-rights game must resolve only on its published side and
// never supply a default when the same game gets moved.
const schedule = runInContext('schedule', radio.Raptors);
const nba = new Set(espn.listTeams('nba').map(row => row.id));
const outlets = new Map([['Sportsnet 590', 'sportsnet-590'], ['TSN Radio 1050', 'tsn-1050']]);
assert.ok(Object.keys(schedule).length, 'Empty split schedule');
for (const [id, [a, b, tip, label]] of Object.entries(schedule)) {
    assert.match(id, /^nba:[0-9]+$/);
    assert.ok((a === 28) !== (b === 28), id);
    const game = { id, league: 'NBA', a: 'nba:' + a, b: 'nba:' + b, start: Date.parse(tip) };
    assert.ok(nba.has(game.a) && nba.has(game.b) && Number.isFinite(game.start), id);
    const side = a === 28 ? 'away' : 'home';
    const matches = () => radio.choices(game, [game], [], stations, [], {}, '')
        .filter(row => row.side === side);
    const expected = outlets.get(label);
    assert.ok(expected, `Unrecognized station for ${id}`);
    assert.deepEqual(Array.from(matches(), row => row.station), [expected], id);
    game.start += 60000;
    assert.equal(matches().length, 0, `Stale assignment for ${id}`);
}
console.log(`\nVerified ${Object.keys(schedule).length} dated Toronto NBA listings separately.`);
