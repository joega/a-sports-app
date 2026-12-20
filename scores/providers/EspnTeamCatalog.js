.import "../model/TeamModel.js" as TeamModel

var CURRENT_TEAMS = [
    [29, "ARI", "Arizona Diamondbacks"], [11, "ATH", "Athletics"],
    [15, "ATL", "Atlanta Braves"], [1, "BAL", "Baltimore Orioles"],
    [2, "BOS", "Boston Red Sox"], [16, "CHC", "Chicago Cubs"],
    [4, "CHW", "Chicago White Sox"], [17, "CIN", "Cincinnati Reds"],
    [5, "CLE", "Cleveland Guardians"], [27, "COL", "Colorado Rockies"],
    [6, "DET", "Detroit Tigers"], [18, "HOU", "Houston Astros"],
    [7, "KC", "Kansas City Royals"], [3, "LAA", "Los Angeles Angels"],
    [19, "LAD", "Los Angeles Dodgers"], [28, "MIA", "Miami Marlins"],
    [8, "MIL", "Milwaukee Brewers"], [9, "MIN", "Minnesota Twins"],
    [21, "NYM", "New York Mets"], [10, "NYY", "New York Yankees"],
    [22, "PHI", "Philadelphia Phillies"], [23, "PIT", "Pittsburgh Pirates"],
    [25, "SD", "San Diego Padres"], [12, "SEA", "Seattle Mariners"],
    [26, "SF", "San Francisco Giants"], [24, "STL", "St. Louis Cardinals"],
    [30, "TB", "Tampa Bay Rays"], [13, "TEX", "Texas Rangers"],
    [14, "TOR", "Toronto Blue Jays"], [20, "WSH", "Washington Nationals"]
];

function sortTeams(left, right) {
  return String(left.name || left.abbreviation || left.id)
    .localeCompare(String(right.name || right.abbreviation || right.id));
}

function listTeams() {
  return CURRENT_TEAMS.map(function(entry) {
    return TeamModel.normalizeTeam({
      league: "mlb",
      providerTeamId: String(entry[0]),
      name: entry[2],
      shortName: entry[2],
      abbreviation: entry[1],
      logoUrl: null,
      link: null
    });
  }).sort(sortTeams);
}
