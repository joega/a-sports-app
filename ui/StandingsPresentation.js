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
