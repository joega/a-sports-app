import QtQuick
import QtTest
import Sports.Scores 1.0
import "qrc:/scores/providers/GameRadioProvider.js" as Football
import "qrc:/scores/providers/NhlRadioProvider.js" as Hockey
import "qrc:/scores/model/TransportOutcome.js" as Outcome

// Opt in during the season. Only fetch club schedules and report row counts.
// A failure can mean a markup change or no upcoming games with assigned times.
TestCase {
    name: "ClubRadio"

    function test_published_data() {
        return ["nhl:29", "nhl:3", "nfl:3", "nfl:5", "nfl:6", "nfl:14", "nfl:16", "nfl:17",
                "nfl:19", "nfl:20", "nfl:21", "nfl:23", "nfl:25", "nfl:26", "nfl:27", "nfl:33"].map(tag => ({tag}))
    }

    function test_published(data) {
        const teamId = data.tag
        const league = teamId.split(":")[0]
        const club = teamId === "nhl:29" ? "CBJ" : "NYR"
        const dateKey = Qt.formatDate(new Date(), "yyyy-MM-dd")
        if (league === "nhl" && !Hockey.supports(club, dateKey))
            skip("Outside the reviewed NHL schedule")
        const url = league === "nhl" ? Hockey.buildUrl(club) : Football.buildUrl(teamId)
        let received = null
        ScoreTransport.request({url, id:1, league, teamId, dateKey, startedAt:Date.now(),
                                kind:"club-radio", host:Outcome.origin(url)}, reply => { received = reply })
        tryVerify(() => received !== null, 45000)
        compare(received.exitCode, 0, Outcome.decode(received.exitCode, received.body).code)
        const rows = league === "nhl" ? Hockey.parsePage(club, received.body) : Football.parse(teamId, received.body)
        verify(rows !== null, "No recognizable dated games")
        console.info(teamId, rows.length, "published radio assignments")
    }
}
