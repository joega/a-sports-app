import QtQuick
import QtTest
import "qrc:/scores" as Scores

// Explicit opt-in only. Use the production gate, cadence and fallback rules.
// Report coverage and counts without printing teams, status or results.
TestCase {
    name: "PublicProviders"
    Scores.LiveScores {
        id: scores
        leagues: ["nhl", "mlb", "nfl", "nba", "college-football",
            "mens-college-basketball", "eng.1", "usa.1"]
    }
    function test_daily() {
        const issues = [];
        scores.enabled = true;
        scores.standings.load("nhl");
        scores.schedule.load("nhl:6");
        tryVerify(() => scores.selected.every(id => scores.statusByLeague[id].state !== "loading")
            && !scores.standings.table("nhl").loading && !scores.schedule.table("nhl:6").loading, 110000);
        for (const id of scores.selected) {
            const status = scores.statusByLeague[id];
            console.info(id, status.provider, status.state, scores.games.filter(g => g.league === id).length, status.errorCode);
            if (status.state !== "fresh")
                issues.push(id);
        }
        const schedule = scores.schedule.table("nhl:6");
        console.info("NHL schedule", schedule.games.length, schedule.message);
        if (!schedule.hasData)
            issues.push("schedule");
        for (const id of scores.standings.leagues) {
            if (id !== "nhl")
                scores.standings.load(id);
            tryVerify(() => !scores.standings.table(id).loading, 45000);
            const table = scores.standings.table(id);
            console.info(id, "standings", table.rows.length, table.message);
            if (!table.hasData || !table.rows.length)
                issues.push(id + " standings");
        }
        scores.enabled = false;
        compare(issues.join(", "), "");
    }
}
