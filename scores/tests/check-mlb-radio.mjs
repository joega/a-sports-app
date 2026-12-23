// Read-only field check. From the repository root, use a saved response on stdin or run:
// curl -fsS --max-time 20 'https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2026-06-19&hydrate=team,linescore,broadcasts' | node scores/tests/check-mlb-radio.mjs
// A station match verifies a listing only. No stream or listener profile is opened.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

// Resolve the local QML JavaScript imports so this check runs the app's parser and resolver.
function load(url) {
    const scope = {};
    const source = readFileSync(url, 'utf8').replace(/^\.pragma library$/m, '')
        .replace(/^\.import "([^"]+)" as (\w+)$/gm, (_, path, name) => {
            scope[name] = load(new URL(path, url));
            return '';
        });
    runInNewContext(source, scope, {filename: url.pathname});
    return scope;
}

const stats = load(new URL('../providers/MlbStatsProvider.js', import.meta.url));
const broadcasts = load(new URL('../../ui/BroadcastStations.js', import.meta.url));
const stations = JSON.parse(readFileSync(new URL('../../audio/stations.json', import.meta.url))).map(s => s.id);
const payload = JSON.parse(readFileSync(0, 'utf8'));
const {games, errors} = stats.parseScoreResponse(payload);
assert.equal(errors.length, 0, JSON.stringify(errors));
assert.ok(games.length && payload.dates.length === 1, 'Expected one MLB schedule day with games');

const schedule = games.map(g => ({a: g.awayTeam.id, b: g.homeTeam.id, start: Date.parse(g.startTime), radio: g.radio}));
const slate = games.map((g, i) => ({id: g.id, league: 'MLB', a: schedule[i].a, b: schedule[i].b, start: schedule[i].start}));
// Independently pin reviewed examples. A missing alias should fail even if both
// the single-label matcher and the game's choice list agree on the omission.
const day = payload.dates[0].date;
const reviewed = new Map({
    '2025-11-01': [
        ['mlb:813024', {away: 'klac', home: 'sportsnet-590'}]
    ],
    '2026-06-12': [
        ['mlb:824102', {away: 'kbme-am'}],
        ['mlb:824020', {away: 'wdae-fm'}],
        ['mlb:823211', {home: 'knbr-am'}],
        ['mlb:824425', {home: 'wtam-am'}],
        ['mlb:824507', {home: 'wlw-am'}],
        ['mlb:824752', {away: 'krld-fm', home: 'weei-fm'}]
    ],
    '2026-06-19': [
        ['mlb:823534', {away: 'wlw-am'}],
        ['mlb:824179', {away: 'wtam-am', home: 'kbme-am'}],
        ['mlb:822966', {away: 'wjfk-fm', home: 'wdae-fm'}],
        ['mlb:823853', {away: 'knbr-am'}],
        ['mlb:824345', {home: 'koa-am'}],
        ['mlb:824663', {away: 'sportsnet-590', home: 'wscr'}],
        ['mlb:824264', {away: 'wmvp-am'}],
        ['mlb:823936', {home: 'klac'}],
        ['mlb:823124', {away: 'weei-fm', home: 'kiro-am'}]
    ]
}[day]);
let listed = 0, matched = 0;
for (const [i, game] of games.entries()) {
    const choices = broadcasts.choices(slate[i], slate, schedule, stations, [], {}, '');
    if (day === '2025-11-01') {
        assert.ok(game.radio.national.includes('ESPN Radio'));
        assert.ok(!choices.some(row => row.station === 'espn-new-york'));
    }
    console.log(day, game.id, game.awayTeam.abbreviation, '@', game.homeTeam.abbreviation);
    for (const side of ['away', 'home']) {
        const labels = game.radio[side];
        const required = reviewed.get(game.id)?.[side];
        if (required)
            assert.ok(labels.length && choices.some(row => row.side === side && row.station === required),
                      `${game.id} ${side} expected ${required} from ${JSON.stringify(labels)}`);
        if (!labels.length) continue;
        listed++;
        const ids = choices.filter(row => row.side === side).map(row => row.station);
        const expected = new Set(labels.map(label => broadcasts.listed([label], stations)).filter(Boolean));
        assert.deepEqual(new Set(ids), expected, game.id + ' ' + side);
        if (ids.length) matched++;
        console.log(' ', side, JSON.stringify(labels), '=>', ids.join(', ') || 'unmatched');
    }
    reviewed.delete(game.id);
}
assert.equal(reviewed.size, 0, 'Missing reviewed games: ' + [...reviewed.keys()].join(', '));
assert.ok(listed, 'No home or away radio labels in this response');
console.log(`${games.length} games, ${matched}/${listed} listed sides matched. Online availability unverified.`);
