.import "TeamModel.js" as TeamModel

var GAME_STATES = {
  SCHEDULED: "scheduled",
  LIVE: "live",
  INTERMISSION: "intermission",
  FINAL: "final",
  POSTPONED: "postponed",
  CANCELED: "canceled",
  UNKNOWN: "unknown",
  MALFORMED: "malformed"
};

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function cleanString(value) {
  if (typeof value !== "string") return null;
  var result = value.trim();
  return result || null;
}

function safeGameUrl(value) {
  var url = cleanString(value);
  if (!url || !/^https:\/\//i.test(url)) return null;
  var match = /^https:\/\/([^/?#]+)(?:[/?#]|$)/i.exec(url);
  if (!match) return null;
  var host = match[1].toLowerCase();
  return host === "espn.com" || host === "www.espn.com"
    || host === "nhl.com" || host === "www.nhl.com"
    || host === "mlb.com" || host === "www.mlb.com" ? url : null;
}

function normalizeLeague(value) {
  var result = cleanString(value);
  return result ? result.toLowerCase() : null;
}

function normalizeProviderGameId(value) {
  if (typeof value === "number" && isFinite(value)) value = String(value);
  return cleanString(value);
}

function normalizeTimestamp(value) {
  if (typeof value !== "string" && !(value instanceof Date)) return null;
  var date = new Date(value);
  if (isNaN(date.getTime())) return null;
  return date.toISOString();
}

function normalizeScore(value) {
  if (typeof value === "string" && /^\d+$/.test(value.trim())) value = Number(value);
  if (typeof value !== "number" || !isFinite(value) || value < 0 || Math.floor(value) !== value)
    return null;
  return value;
}

function normalizePeriod(value) {
  if (typeof value === "string" && /^\d+$/.test(value.trim())) value = Number(value);
  if (typeof value !== "number" || !isFinite(value) || value < 1 || Math.floor(value) !== value)
    return null;
  return value;
}

function normalizeBroadcasts(value) {
  var labels = [];
  var seen = {};
  if (!value || typeof value !== "object" || typeof value.length !== "number"
      || !isFinite(value.length) || value.length < 0 || Math.floor(value.length) !== value.length) return labels;
  for (var i = 0; i < Math.min(value.length, 32) && labels.length < 8; i++) {
    if (typeof value[i] !== "string" || value[i].length > 192) continue;
    var label = value[i].replace(/\s+/g, " ").trim();
    var key = "$" + label.toLowerCase();
    if (!label || label.length > 48 || seen[key]) continue;
    seen[key] = true;
    labels.push(label);
  }
  return labels;
}

function normalizeState(value) {
  var state = cleanString(value);
  if (!state) return GAME_STATES.UNKNOWN;

  state = state.toLowerCase().replace(/[ _-]+/g, "");
  if (state === "scheduled" || state === "pregame" || state === "notstarted")
    return GAME_STATES.SCHEDULED;
  if (state === "live" || state === "inprogress" || state === "playing")
    return GAME_STATES.LIVE;
  if (state === "intermission" || state === "halftime" || state === "break")
    return GAME_STATES.INTERMISSION;
  if (state === "final" || state === "finished" || state === "completed")
    return GAME_STATES.FINAL;
  if (state === "postponed" || state === "delayed") return GAME_STATES.POSTPONED;
  if (state === "canceled" || state === "cancelled") return GAME_STATES.CANCELED;
  return GAME_STATES.UNKNOWN;
}

function emptyGame(state) {
  return {
    id: null,
    league: null,
    providerGameId: null,
    startTime: null,
    endTime: null,
    status: state || GAME_STATES.UNKNOWN,
    statusDetail: null,
    liveDetail: "",
    period: null,
    periodLabel: null,
    clock: null,
    awayTeam: null,
    homeTeam: null,
    awayScore: null,
    homeScore: null,
    venue: null,
    venueCity: null,
    venueState: null,
    venueCountry: null,
    venueProvider: null,
    venueId: null,
    neutralSite: null,
    broadcasts: [],
    radio: {home: [], away: [], national: []},
    link: null,
    lastUpdated: null,
    isValid: false
  };
}

function normalizeGame(input) {
  if (!isRecord(input)) return emptyGame(GAME_STATES.MALFORMED);

  var league = normalizeLeague(input.league);
  var providerGameId = normalizeProviderGameId(input.providerGameId);
  if (!league || !providerGameId) return emptyGame(GAME_STATES.MALFORMED);

  var status = normalizeState(input.status);
  var awayTeam = TeamModel.normalizeTeam(input.awayTeam);
  var homeTeam = TeamModel.normalizeTeam(input.homeTeam);

  return {
    id: league + ":" + providerGameId,
    league: league,
    providerGameId: providerGameId,
    startTime: normalizeTimestamp(input.startTime),
    endTime: normalizeTimestamp(input.endTime),
    status: status,
    statusDetail: cleanString(input.statusDetail),
    liveDetail: status === "live" ? cleanString(input.liveDetail) || "" : "",
    period: normalizePeriod(input.period),
    periodLabel: cleanString(input.periodLabel),
    clock: cleanString(input.clock),
    awayTeam: awayTeam,
    homeTeam: homeTeam,
    awayScore: normalizeScore(input.awayScore),
    homeScore: normalizeScore(input.homeScore),
    venue: cleanString(input.venue),
    venueCity: cleanString(input.venueCity),
    venueState: cleanString(input.venueState),
    venueCountry: cleanString(input.venueCountry),
    venueProvider: cleanString(input.venueProvider),
    venueId: normalizeProviderGameId(input.venueId),
    neutralSite: typeof input.neutralSite === "boolean" ? input.neutralSite : null,
    broadcasts: normalizeBroadcasts(input.broadcasts),
    radio: {home: normalizeBroadcasts(input.radio?.home), away: normalizeBroadcasts(input.radio?.away),
            national: normalizeBroadcasts(input.radio?.national)},
    link: safeGameUrl(input.link),
    lastUpdated: normalizeTimestamp(input.lastUpdated),
    isValid: true
  };
}

function createDefaultGame() {
  return emptyGame(GAME_STATES.UNKNOWN);
}
