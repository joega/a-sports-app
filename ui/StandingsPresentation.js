.pragma library
// From Sportray (see scores/Sportray-LICENSE.txt).
// Presentation of normalized standings only; provider ordering stays intact.
function columnsForLeague(leagueId) {
  var league = String(leagueId || "").toLowerCase();
  if (league === "nhl") return [
    {key: "played", label: "GP"}, {key: "wins", label: "W"},
    {key: "losses", label: "L"}, {key: "ties", label: "OTL"}, {key: "points", label: "PTS"}
  ];
  if (league === "eng.1" || league === "usa.1") return [
    {key: "played", label: "GP"}, {key: "wins", label: "W"},
    {key: "draws", label: "D"}, {key: "losses", label: "L"},
    {key: "points", label: "PTS"}
  ];
  if (league === "nfl") return [
    {key: "wins", label: "W"}, {key: "losses", label: "L"}, {key: "ties", label: "T"}
  ];
  return [{key: "wins", label: "W"}, {key: "losses", label: "L"}];
}


function metricValue(standing, key) {
  var value = standing ? standing[key] : null;
  return typeof value === "number" && isFinite(value) ? String(value) : "—";
}

function context(row) {
  if (!row) return "";
  var parts = [];
  if (row.lastTen) parts.push(qsTr("Last 10: %1").arg(row.lastTen));
  if (row.streak) parts.push(qsTr("Streak: %1").arg(row.streak));
  if (row.division) parts.push(row.division + (row.divisionRank ? " #" + row.divisionRank : ""));
  if (row.playoffSeed) parts.push(qsTr("Seed %1").arg(row.playoffSeed));
  if (row.clinch) parts.push(qsTr("Playoffs clinched"));
  return parts.join(" · ");
}
