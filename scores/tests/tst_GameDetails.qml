import QtQuick
import QtTest
import "../model/GameDetailModel.js" as Details
import "../model/RecentForm.js" as Form
import "../model/DateModel.js" as Dates

TestCase {
    name: "GameDetails"

    function test_providerLinks() {
        const source = "https://www.espn.com/nba/game/_/gameId/123"
        const preview = "https://espn.com/preview?id=123"
        compare(Details.providerLinks({link: source, links: [
            {key: "preview", label: "Untrusted", url: preview},
            {key: "preview", url: source}, {key: "highlights", url: source},
            {key: "constructor", url: preview}
        ]}), [{key: "source", label: "ESPN game", url: source},
            {key: "preview", label: "Preview", url: preview}])
        for (const host of ["nhl.com", "www.mlb.com", "www.espn.com"]) {
            const url = "https://" + host + "/game/1"
            compare(Details.providerUrl(url), url)
        }
        for (const url of ["file:///tmp/1", "http://espn.com/game", "https://espn.com@invalid.test/",
            "https://nhl.com.invalid.test/", "https://www.mlb.com:8080/", "https://espn.com/a b",
            "https://espn.com/a\nb", "https://espn.com/\\bad", "https://espn.com/" + "a".repeat(2048)]) {
            compare(Details.providerLinks({link: url, links: [{key: "preview", url}]}), [])
            compare(Details.normalizeSource({url}, null).url, null)
        }
    }

    readonly property double now: new Date(2026, 10, 20, 12).getTime()
    readonly property string today: Dates.localDateKey(now)

    function matchup(league) {
        return {id: league + ":101", league, status: "scheduled", isValid: true,
            startTime: new Date(now + 3600000).toISOString(),
            awayTeam: {id: league + ":1", league}, homeTeam: {id: league + ":2", league}}
    }

    function test_records() {
        const hockey = matchup("nhl")
        hockey.seasonRecords = {away: "8-4-1", home: "7-5-2"}
        compare(Details.pregameSeasonRecords(hockey, null), hockey.seasonRecords)
        hockey.status = "live"
        compare(Details.pregameSeasonRecords(hockey, null), null)

        const game = matchup("nba")
        const table = {leagueId: "nba", hasData: true, lastSuccessAt: new Date(now).toISOString(),
            season: {start: "2026-10-01", end: "2027-04-01"},
            rows: [{team: game.awayTeam, league: "nba", wins: 8, losses: 4},
                   {team: game.homeTeam, league: "nba", wins: 6, losses: 5}]}
        compare(Details.pregameSeasonRecords(game, table),
            {away: "8-4", home: "6-5", updatedAt: table.lastSuccessAt})
        for (const patch of [{stale: true}, {errorCode: "partial-data"}, {rows: table.rows.slice(1)},
                 {lastSuccessAt: "2026-12-01"}, {season: {start: "2025-10-01", end: "2026-05-01"}}])
            compare(Details.pregameSeasonRecords(game, Object.assign({}, table, patch)), null)
    }

    function sample(game) {
        const games = []
        const covered = [today]
        for (let i = 1; i <= 6; ++i) {
            const dateKey = Dates.addDays(today, -i)
            covered.push(dateKey)
            games.unshift(Object.assign({}, game, {
                id: game.league + ":" + i, status: "final", timeKnown: true, dateKey,
                startTime: Dates.parseDateKey(dateKey).toISOString(), awayScore: i % 2 + 1, homeScore: 1.0 + (i + 1) % 2
            }))
        }
        return {id: game.awayTeam.id, games, covered, startDate: covered[6], updated: now}
    }

    function test_recentForm() {
        const game = matchup("nhl")
        const cache = sample(game)
        const form = item => Form.project(game, item, now, 60000)
        compare(form(cache), ["W", "L", "W", "L", "W"])
        compare(form(Object.assign({}, cache, {id: game.homeTeam.id})), ["L", "W", "L", "W", "L"])
        for (const patch of [{updated: now - 60000}, {failed: true}, {covered: cache.covered.slice(0, 4)},
                 {id: "nhl:7"}, {games: cache.games.slice(2)}])
            compare(form(Object.assign({}, cache, patch)), null)
        for (const patch of [{status: "live"}, {status: "scheduled"}, {timeKnown: false},
                 {awayScore: null}, {awayScore: 1}, {id: cache.games[4].id}]) {
            const item = sample(game)
            Object.assign(item.games[5], patch)
            compare(form(item), null)
        }
        game.status = "live"
        compare(form(cache), null)
    }

    function test_nbaRegularSeason() {
        const game = matchup("nba")
        const cache = sample(game)
        const form = () => Form.project(game, cache, now, 60000)
        compare(form(), null)
        const phase = {startDate: cache.startDate, endDate: today, scheduledIds: [game.id],
            entries: cache.games.map(row => ({game: row, timeKnown: true, dateKey: row.dateKey}))}
        cache.regularSeasonForm = [phase]
        cache.partial = true
        compare(form(), ["W", "L", "W", "L", "W"])
        phase.scheduledIds = ["nba:999"]
        compare(form(), null)
    }
}
