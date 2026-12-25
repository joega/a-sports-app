import QtQuick
import QtTest
import "../providers/NhlProvider.js" as Nhl
import "../providers/EspnProvider.js" as Espn
import "../../ui/StandingsPresentation.js" as Presentation
import "../../ui" as Ui

TestCase {
    id: app
    name: "TeamStandings"
    when: windowShown
    visible: true
    width: 996
    height: 480
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    function accentFill(alpha) { return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    // Keep sourceSize fixed so resizing the list cannot repeat badge requests.
    Item { id: stage; property real unit: 0 }
    property var session: ({radio, catalog: {source: {standings: service}, teams: {}}})
    QtObject {
        id: radio
        property bool protectedLeague: false
        function standingsHidden(league) { return protectedLeague && league === "nhl"; }
    }
    QtObject {
        id: service
        property bool masked: false
        property var leagues: ["nhl"]
        property var calls: []
        property var visitor
        property var groups: []
        function table(id) {
            return {groups, hasData: true, stale: true, errorCode: "partial-data",
                message: "Standings update incomplete.", canRefresh: true};
        }
        function load(id, force, owner) {
            calls.push([id, force]);
            visitor = owner;
        }
        function release(owner) {
            if (owner === visitor)
                visitor = null;
        }
    }
    Component { id: tab; Ui.TeamStandings { anchors.fill: parent } }
    function init() {
        failOnWarning(/.*/);
        service.calls = [];
        service.groups = [];
        radio.protectedLeague = false;
    }
    function test_providerContext() {
        const nhl = {teamAbbrev: "BOS", conferenceName: "East", l10Wins: 7,
            l10Losses: 2, l10OtLosses: 1, streakCode: "W", streakCount: 3,
            divisionName: "Atlantic", divisionSequence: 2, clinchIndicator: "x"};
        const project = () => Presentation.context(Nhl.parseStandingsResponse({standings: [nhl]}).rows[0]);
        compare(project(), "Last 10: 7-2-1 · Streak: W3 · Atlantic #2 · Playoffs clinched");
        Object.assign(nhl, {l10Wins: 3, streakCount: -1, divisionName: null, clinchIndicator: "?"});
        compare(project(), "");
        const entry = {team: {id: "1"}, rank: 3, stats: [
            {name: "Last Ten Games", displayValue: "6-4"}, {name: "streak", displayValue: "L 2"},
            {name: "playoffSeed", value: 5}
        ]};
        const row = Espn.parseStandingsResponse({standings: [{entries: [entry]}]}, "nba").rows[0];
        compare(row.rank, 3);
        compare(Presentation.context(row), "Last 10: 6-4 · Streak: L2 · Seed 5");
    }
    function test_formColumns() {
        const rows = [{lastTen: "7-2-1", division: "Atlantic"}, {streak: "W3"}];
        const columns = Presentation.tableColumns("nhl", [{rows}]);
        compare(columns.map(c => c.label), ["GP", "W", "L", "OTL", "PTS", "Last 10", "Streak"]);
        compare(Presentation.metricValue(rows[0], "lastTen"), "7-2-1");
        compare(Presentation.metricValue(rows[0], "streak"), "—");
        compare(Presentation.context(rows[0], false), "Atlantic");
        compare(Presentation.tableColumns("nba", [{rows: [{wins: 0}]}]).map(c => c.label), ["W", "L"]);
        compare(Presentation.metricValue({wins: 0}, "wins"), "0");
        compare(Presentation.tableColumns("nba", [{rows: [{streak: "L2"}]}]).map(c => c.label), ["W", "L", "Streak"]);
    }
    function test_selection() {
        const rows = Array.from({length: 10}, (_, i) => ({
            team: {id: "nhl:" + i, name: "Team " + i}, rank: null, wins: i
        }));
        // The Quick Test engine doesn't register the desktop badge provider.
        for (const row of rows)
            ignoreWarning(/.*Invalid image provider.*badges.*/);
        const page = createTemporaryObject(tab, app, {team: "nhl:9"});
        compare(page.group, null);
        service.groups = [{label: "Other", rows: [{team: {id: "nhl:99"}}]}, {label: "East", rows}];
        tryCompare(service, "visitor", page);
        compare(page.group.label, "East");
        compare(page.group.rows, rows);
        compare(page.selectedIndex, 9);
        const list = findChild(page, "teamStandingsList");
        tryVerify(() => list.atYEnd);
        verify(list.itemAtIndex(9).selected);
        compare(findChild(page, "teamStandingsStatus").text, "Standings update incomplete.");
        const retry = findChild(page, "teamStandingsRefresh");
        compare(retry.text, "Retry");
        retry.clicked();
        compare(service.calls, [["nhl", false], ["nhl", true]]);
        radio.protectedLeague = true;
        compare(service.visitor, null);
        compare(page.table, null);
        compare(list.count, 0);
        verify(!retry.visible);
    }
    function test_unavailable() {
        radio.protectedLeague = true;
        const page = createTemporaryObject(tab, app, {team: "nhl:1"});
        const status = findChild(page, "teamStandingsStatus");
        verify(status.text.includes("hidden"));
        wait(1);
        compare(service.calls, []);
        page.team = "college-football:1";
        verify(status.text.includes("unavailable"));
        wait(1);
        compare(service.calls, []);
        page.team = "nhl:1";
        radio.protectedLeague = false;
        tryCompare(service, "visitor", page);
        compare(page.selectedIndex, -1);
        compare(page.group, null);
        compare(service.calls, [["nhl", false]]);
    }
}
