.import "../model/TeamModel.js" as TeamModel

var CURRENT_TEAMS = [
  [24, "ANA", "Anaheim Ducks", "ana"],
  [6, "BOS", "Boston Bruins", "bos"],
  [7, "BUF", "Buffalo Sabres", "buf"],
  [12, "CAR", "Carolina Hurricanes", "car"],
  [29, "CBJ", "Columbus Blue Jackets", "cbj"],
  [20, "CGY", "Calgary Flames", "cgy"],
  [16, "CHI", "Chicago Blackhawks", "chi"],
  [21, "COL", "Colorado Avalanche", "col"],
  [25, "DAL", "Dallas Stars", "dal"],
  [17, "DET", "Detroit Red Wings", "det"],
  [22, "EDM", "Edmonton Oilers", "edm"],
  [13, "FLA", "Florida Panthers", "fla"],
  [26, "LAK", "Los Angeles Kings", "la"],
  [30, "MIN", "Minnesota Wild", "min"],
  [8, "MTL", "Montréal Canadiens", "mtl"],
  [1, "NJD", "New Jersey Devils", "nj"],
  [18, "NSH", "Nashville Predators", "nsh"],
  [2, "NYI", "New York Islanders", "nyi"],
  [3, "NYR", "New York Rangers", "nyr"],
  [9, "OTT", "Ottawa Senators", "ott"],
  [4, "PHI", "Philadelphia Flyers", "phi"],
  [5, "PIT", "Pittsburgh Penguins", "pit"],
  [55, "SEA", "Seattle Kraken", "sea"],
  [28, "SJS", "San Jose Sharks", "sj"],
  [19, "STL", "St. Louis Blues", "stl"],
  [14, "TBL", "Tampa Bay Lightning", "tb"],
  [10, "TOR", "Toronto Maple Leafs", "tor"],
  [68, "UTA", "Utah Mammoth", "utah"],
  [23, "VAN", "Vancouver Canucks", "van"],
  [54, "VGK", "Vegas Golden Knights", "vgk"],
  [52, "WPG", "Winnipeg Jets", "wpg"],
  [15, "WSH", "Washington Capitals", "wsh"]
];

function sortTeams(left, right) {
  return String(left.name || left.abbreviation || left.id)
    .localeCompare(String(right.name || right.abbreviation || right.id));
}

function listTeams() {
  return CURRENT_TEAMS.map(function(entry) {
    return TeamModel.normalizeTeam({
      league: "nhl",
      providerTeamId: String(entry[0]),
      name: entry[2],
      shortName: entry[2],
      abbreviation: entry[1],
      logoUrl: "https://a.espncdn.com/i/teamlogos/nhl/500/" + entry[3] + ".png",
      link: null
    });
  }).sort(sortTeams);
}
