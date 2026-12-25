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
  if (key === "lastTen" || key === "streak") return value || "—";
  return typeof value === "number" && isFinite(value) ? String(value) : "—";
}

function context(row, includeForm = true) {
  if (!row) return "";
  var parts = [];
  if (includeForm && row.lastTen) parts.push(qsTr("Last 10: %1").arg(row.lastTen));
  if (includeForm && row.streak) parts.push(qsTr("Streak: %1").arg(row.streak));
  if (row.division) parts.push(row.division + (row.divisionRank ? " #" + row.divisionRank : ""));
  if (row.playoffSeed) parts.push(qsTr("Seed %1").arg(row.playoffSeed));
  if (row.clinch) parts.push(qsTr("Playoffs clinched"));
  return parts.join(" · ");
}

// Keep form in aligned columns when supplied by the provider. Reserve more
// room for a hockey record with overtime losses than for a single count.
function tableColumns(league, groups) {
  const columns = columnsForLeague(league);
  if (groups.some(group => group.rows.some(row => row.lastTen)))
    columns.push({key: "lastTen", label: qsTr("Last 10"), weight: 1.65});
  if (groups.some(group => group.rows.some(row => row.streak)))
    columns.push({key: "streak", label: qsTr("Streak"), weight: 1.35});
  return columns;
}

function unitWidth(columns, available) {
  return Math.min(106, Math.floor(available / columns.reduce((sum, c) => sum + (c.weight || 1), 0)));
}
