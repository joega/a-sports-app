.import "../model/GameModel.js" as GameModel
.import "../model/ResponsePolicy.js" as ResponsePolicy

var ESPN_BASE_URL = "https://site.api.espn.com/apis/site/v2/sports";

var ESPN_PROVIDER = "espn";
var MAX_EVENTS = ResponsePolicy.MAX_EVENTS;
var LEAGUE_METADATA = {
  mlb: {id: "mlb", displayName: "MLB", sport: "baseball", slug: "mlb"},
};

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function cleanString(value) {
  if (typeof value !== "string") return null;
  var result = value.trim();
  return result || null;
}

function providerId(value) {
  if (typeof value === "number" && isFinite(value)) value = String(value);
  return cleanString(value);
}

function integerOrNull(value) {
  if (typeof value === "string" && /^\d+$/.test(value.trim())) value = Number(value);
  if (typeof value !== "number" || !isFinite(value) || value < 0 || Math.floor(value) !== value)
    return null;
  return value;
}

function safeLogoUrl(value) {

  var url = cleanString(value);
  if (!url || !/^https:\/\//i.test(url)) return null;
  var match = /^https:\/\/([^/?#]+)(?:[/?#]|$)/i.exec(url);
  if (!match) return null;
  return match[1].toLowerCase() === "a.espncdn.com" ? url : null;
}

function safeGameUrl(value) {
  var url = cleanString(value);
  if (!url || !/^https:\/\//i.test(url)) return null;
  var match = /^https:\/\/([^/?#]+)(?:[/?#]|$)/i.exec(url);
  if (!match) return null;
  var host = match[1].toLowerCase();
  return host === "espn.com" || host === "www.espn.com" ? url : null;
}

function normalizeTimestamp(value) {
  if (typeof value !== "string") return null;
  var date = new Date(value);
  return isNaN(date.getTime()) ? null : date.toISOString();
}

function metadataFor(leagueId) {
  if (typeof leagueId !== "string") return null;
  var normalized = leagueId.trim().toLowerCase();
  return LEAGUE_METADATA[normalized] || null;
}

function buildScoreUrl(leagueId, date) {
  var metadata = metadataFor(leagueId);
  if (!metadata) return null;

  var url = ESPN_BASE_URL + "/" + metadata.sport + "/" + metadata.slug + "/scoreboard";
  if (date === undefined || date === null || date === "") return url;
  if (typeof date !== "string" || !/^\d{8}$/.test(date)) return null;
  return url + "?dates=" + date;
}

function buildGameUrl(leagueId, providerGameId) {
  var metadata = metadataFor(leagueId);
  var gameId = providerId(providerGameId);
  if (!metadata || !gameId) return null;
  var sportPath = metadata.sport === "soccer" ? "soccer" : metadata.slug;
  return "https://www.espn.com/" + sportPath + "/game/_/gameId/" + gameId;
}

function errorFor(leagueId, code, index) {
  return {
    provider: ESPN_PROVIDER,
    league: leagueId || null,
    endpoint: buildScoreUrl(leagueId) || ESPN_BASE_URL,
    index: index === undefined ? null : index,
    code: code
  };
}

function findLink(links) {
  if (!Array.isArray(links)) return null;
  var first = null;
  for (var i = 0; i < links.length; i++) {
    if (!isRecord(links[i])) continue;
    var href = safeGameUrl(links[i].href);
    if (!href) continue;
    if (Array.isArray(links[i].rel) && links[i].rel.indexOf("event") !== -1) return href;
    if (!first) first = href;
  }
  return first;
}

function teamLink(team) {
  if (!isRecord(team)) return null;
  var links = team.links;
  if (!Array.isArray(links)) return null;
  for (var i = 0; i < links.length; i++) {
    if (!isRecord(links[i])) continue;
    var href = safeGameUrl(links[i].href);
    if (href) return href;
  }
  return null;
}

function normalizeTeam(competitor, leagueId) {
  if (!isRecord(competitor) || !isRecord(competitor.team)) return null;
  var team = competitor.team;
  var providerTeamId = providerId(competitor.id || team.id);
  if (!providerTeamId) return null;
  return {
    id: leagueId + ":" + providerTeamId,
    league: leagueId,
    providerTeamId: providerTeamId,
    name: cleanString(team.displayName) || cleanString(team.name),
    shortName: cleanString(team.shortDisplayName) || cleanString(team.name),
    abbreviation: cleanString(team.abbreviation),
    primaryColor: cleanString(team.color),
    logoUrl: safeLogoUrl(team.logo),
    link: teamLink(team)
  };
}

function normalizeStatus(status) {
  if (!isRecord(status) || !isRecord(status.type)) return "unknown";
  var state = cleanString(status.type.state);
  state = state ? state.toLowerCase() : null;
  var typeName = cleanString(status.type.name);
  typeName = typeName ? typeName.toUpperCase() : "";

  if (typeName.indexOf("POSTPON") !== -1 || typeName.indexOf("DELAY") !== -1) return "postponed";
  if (typeName.indexOf("CANCEL") !== -1) return "canceled";
  if (state === "post" || status.type.completed === true) return "final";
  if (state === "pre") return "scheduled";
  if (state === "in") {
    if (typeName.indexOf("HALFTIME") !== -1 || typeName.indexOf("INTERMISSION") !== -1
      || typeName.indexOf("BREAK") !== -1) return "intermission";
    return "live";
  }
  return "unknown";
}

function statusDetail(status) {
  if (!isRecord(status) || !isRecord(status.type)) return null;
  return cleanString(status.type.detail) || cleanString(status.type.shortDetail)
    || cleanString(status.type.description);
}

function statusPeriod(status) {
  return isRecord(status) ? integerOrNull(status.period) : null;
}

function statusClock(status, normalizedStatus) {
  if (!isRecord(status) || normalizedStatus === "scheduled") return null;
  return cleanString(status.displayClock);
}

function scoreFor(competitor, normalizedStatus) {
  if (normalizedStatus === "scheduled") return null;
  return isRecord(competitor) ? integerOrNull(competitor.score) : null;
}

function findCompetition(event) {
  if (!isRecord(event) || !Array.isArray(event.competitions) || event.competitions.length === 0)
    return null;
  return isRecord(event.competitions[0]) ? event.competitions[0] : null;
}

function broadcastLabels(competition) {
  var labels = [], seen = {}, records = [], typed = false;
  var sources = [competition.geoBroadcasts, competition.broadcasts];
  for (var s = 0; s < sources.length; s++) {
    var source = Array.isArray(sources[s]) ? sources[s] : [];
    for (var i = 0; i < source.length && records.length < 32; i++) {
      if (!isRecord(source[i])) { records.push(null); continue; }
      records.push(source[i]);
      if (isRecord(source[i].type)) typed = true;
    }
  }
  function add(value) {
    if (labels.length >= 8 || typeof value !== "string" || value.length > 192) return;
    var label = value.replace(/\s+/g, " ").trim();
    var key = "$" + label.toLowerCase();
    if (!label || label.length > 48 || seen[key]) return;
    seen[key] = true;
    labels.push(label);
  }
  for (var r = 0; r < records.length && labels.length < 8; r++) {
    var entry = records[r];
    if (!entry) continue;
    if (typed) {
      if (!isRecord(entry.type)) continue;
      var id = providerId(entry.type.id);
      var name = (cleanString(entry.type.shortName) || "").toLowerCase();
      if (id === "5" || name === "radio") continue;
      if (id === "1" || id === "4" || id === "6"
          || (!id && (name === "tv" || name === "streaming" || name === "subscription package")))
        add(isRecord(entry.media) ? entry.media.shortName : null);
    } else if (Array.isArray(entry.names)) {
      // Daily scoreboards have an older untyped names shape. Never use it to
      // reintroduce a station excluded by available typed metadata.
      for (var n = 0; n < Math.min(entry.names.length, 16) && labels.length < 8; n++)
        add(entry.names[n]);
    }
  }
  return labels;
}

function parseGame(event, leagueId) {
  if (!isRecord(event)) return null;
  var competition = findCompetition(event);
  if (!competition || !Array.isArray(competition.competitors)) return null;

  var away = null;
  var home = null;
  for (var i = 0; i < competition.competitors.length; i++) {
    var competitor = competition.competitors[i];
    if (!isRecord(competitor)) continue;
    if (competitor.homeAway === "away" && !away) away = competitor;
    if (competitor.homeAway === "home" && !home) home = competitor;
  }
  var awayTeam = normalizeTeam(away, leagueId);
  var homeTeam = normalizeTeam(home, leagueId);
  var providerGameId = providerId(event.id || competition.id);
  if (!providerGameId || !awayTeam || !homeTeam) return null;

  var status = isRecord(competition.status) ? competition.status
    : (isRecord(event.status) ? event.status : null);
  var normalizedStatus = normalizeStatus(status);
  var detail = statusDetail(status);
  var period = statusPeriod(status);
  var periodLabel = normalizedStatus === "live" || normalizedStatus === "intermission" ? detail : null;

  var game = {
    id: leagueId + ":" + providerGameId,
    league: leagueId,
    providerGameId: providerGameId,
    startTime: normalizeTimestamp(event.date || event.startDate || competition.date),
    endTime: null,
    status: normalizedStatus,
    statusDetail: detail,
    period: period,
    periodLabel: periodLabel,
    clock: statusClock(status, normalizedStatus),
    awayTeam: awayTeam,
    homeTeam: homeTeam,
    awayScore: scoreFor(away, normalizedStatus),
    homeScore: scoreFor(home, normalizedStatus),
    venue: isRecord(competition.venue) ? cleanString(competition.venue.fullName) : null,
    broadcasts: broadcastLabels(competition),
    link: findLink(event.links) || buildGameUrl(leagueId, providerGameId),
    lastUpdated: null,
    isValid: true
  };
  game = GameModel.normalizeGame(game);
  return game;
}

function parseScoreboardResponse(payload, leagueId) {
  var result = {games: [], errors: []};
  var metadata = metadataFor(leagueId);
  if (!metadata) {
    result.errors.push(errorFor(leagueId, "unsupported-league", null));
    return result;
  }
  if (!isRecord(payload) || !Array.isArray(payload.events)) {
    result.errors.push(errorFor(leagueId, "invalid-scoreboard-response", null));
    return result;
  }
  if (payload.events.length > MAX_EVENTS) {
    result.errors.push(errorFor(metadata.id, "too-many-events", null));
    return result;
  }

  for (var i = 0; i < payload.events.length; i++) {
    var game = parseGame(payload.events[i], metadata.id);
    if (!game || game.status === "malformed" || game.isValid !== true) {
      result.errors.push(errorFor(metadata.id, "invalid-event", i));
      continue;
    }
    result.games.push(game);
  }
  return result;
}
