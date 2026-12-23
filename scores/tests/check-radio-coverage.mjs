// Offline inventory of usual stations. Listing-only feeds and UK slots are separate.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

function read(path) {
    return readFileSync(new URL(path, import.meta.url), 'utf8');
}

// Only read data tables. No QML imports or external services are needed.
function table(path, name) {
    return runInNewContext(read(path).replace(/^\..*$/gm, '') + '\n' + name, {}, {filename: path});
}

const catalog = JSON.parse(read('../../audio/stations.json'));
const stations = new Set(catalog.map(row => row.id));
assert.equal(stations.size, catalog.length, 'Duplicate station ID');
const source = '../../ui/BroadcastStations.js';
const teams = table(source, 'teams');
const aliases = table(source, 'aliases');
for (const [key, station] of Object.entries({...teams, ...aliases}))
    assert.ok(stations.has(station), key + ' refers to missing station ' + station);

const leagues = {...table('../providers/EspnTeamCatalog.js', 'CURRENT_TEAMS'),
    nhl: table('../providers/NhlTeamCatalog.js', 'CURRENT_TEAMS')};
console.log(stations.size, 'stations,', Object.keys(teams).length, 'usual team assignments');
console.log('League | Usual | In static picker | Picker teams without defaults');
for (const [league, rows] of Object.entries(leagues)) {
    const ids = Object.keys(teams).filter(key => key.startsWith(league + ':'));
    const missing = rows.filter(([id]) => !teams[league + ':' + id]);
    const covered = rows.length - missing.length;
    if (!league.includes('college'))
        assert.equal(covered, ids.length, league + ' has an unknown team ID');
    console.log(league, '|', ids.length, '|', covered + '/' + rows.length, '|',
        missing.map(([, abbr]) => abbr).join(' '));
}
for (const id of Object.keys(teams))
    assert.ok(Object.hasOwn(leagues, id.split(':')[0]), 'Unknown league in ' + id);
