import QtQuick
import QtTest
import Sports.Scores 1.0
import "qrc:/scores/providers/EspnGameReport.js" as Espn
import "qrc:/scores/providers/LeagueGameReport.js" as League
import "qrc:/scores/model/TransportOutcome.js" as Outcome

// Opt-in production transport check against completed games. No profile or recording.
TestCase {
    name: "PublishedReports"

    function test_public_data() {
        return [
            ["nhl","2024020001","1","7","nhl","box"],
            ["nhl","2024020001","1","7","nhl","plays"],
            ["mlb","745444","19","25","mlb-stats"],
            ["mlb","401809302","19","14"],
            ["nba","401766128","11","25"],
            ["nfl","401671889","12","21"],
            ["college-football","401677192","194","87"],
            ["mens-college-basketball","401746082","57","248"],
            ["eng.1","704649","375","349"],
            ["usa.1","727019","182","17606"]
        ].map(([league, providerGameId, away, home, venueProvider = "espn", kind = "box"]) => ({
            tag:league + "-" + venueProvider + "-" + kind, kind, game:{league, providerGameId, venueProvider,
                awayTeam:{providerTeamId:away},homeTeam:{providerTeamId:home}}
        }))
    }

    function test_public(data) {
        const g = data.game, kind = data.kind
        const url = League.url(g, kind) || Espn.url(g)
        let received = null
        ScoreTransport.request({url, id:1, league:g.league, providerGameId:g.providerGameId,
            dateKey:Qt.formatDate(new Date(), "yyyy-MM-dd"), startedAt:Date.now(),
            kind:"game-" + kind, host:Outcome.origin(url)}, reply => { received = reply })
        tryVerify(() => received !== null, 45000)
        compare(received.exitCode, 0, Outcome.decode(received.exitCode, received.body).code)
        const payload = JSON.parse(received.body)
        const report = League.url(g, kind) ? League.parse(g, payload, kind) : Espn.parse(g, payload)
        verify(!!report)
        if (kind === "box")
            verify(report.players.length > 0 && report.stats.length > 0)
        if (kind === "plays" || g.league !== "nhl")
            verify(report.scoring.length > 0 && report.plays.length > 0)
        console.info(data.tag, report.stats.length, "team stats,", report.players.length, "player groups,",
                     report.scoring.length, "scoring events,", report.plays.length, "plays")
    }
}
