var NHL = {
  id: "nhl",
  name: "NHL",
  displayName: "NHL",
  enabledByDefault: true,
  provider: "nhl",
  standingsSupported: true
};

var MLB = {id: "mlb", name: "MLB", displayName: "MLB", enabledByDefault: true,
    provider: "espn", sport: "baseball", slug: "mlb", standingsSupported: true,
    fallbackProviders: ["mlb-stats"]};

var LEAGUES = {nhl: NHL, mlb: MLB};
var ALL_LEAGUES = [NHL, MLB];

function listLeagues() {
  return ALL_LEAGUES.slice();
}

function getLeague(leagueId) {
  var normalized = normalizeLeagueId(leagueId);
  return normalized && LEAGUES[normalized] ? LEAGUES[normalized] : null;
}

function normalizeLeagueId(leagueId) {
  if (typeof leagueId !== "string") return null;
  var value = leagueId.trim().toLowerCase();
  return value || null;
}

// Ordered per-league provider candidates for the fallback chain policy. The
// first entry is the league's primary provider. Every id must be a verified
// adapter in this repository; unknown leagues have no chain. A league may
// carry reviewed fallback provider ids behind its primary adapter.
function providerChain(leagueId) {
  var league = getLeague(leagueId);
  if (!league || !league.provider) return null;
  var chain = [league.provider];
  if (Array.isArray(league.fallbackProviders)) {
    for (var i = 0; i < league.fallbackProviders.length; i++) {
      if (league.fallbackProviders[i]) chain.push(league.fallbackProviders[i]);
    }
  }
  return chain;
}

function defaultLeagueIds() {
  return listLeagues().filter(function(league) {
    return league.enabledByDefault;
  }).map(function(league) {
    return league.id;
  });
}
