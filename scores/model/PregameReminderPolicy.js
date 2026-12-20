.pragma library
// Adapted from Sportray (see scores/Sportray-LICENSE.txt). Callers have
// already selected followed games. Quiet hours affect delivery, not eligibility.

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function integer(value) {
  return typeof value === "number" && isFinite(value) && Math.floor(value) === value;
}

function pad(value) {
  var text = String(value);
  return text.length < 2 ? "0" + text : text;
}

function localDateKey(timestampMs) {
  var date = new Date(timestampMs);
  if (isNaN(date.getTime())) return "";
  var year = date.getFullYear();
  var month = pad(date.getMonth() + 1);
  var day = pad(date.getDate());
  return year + "-" + month + "-" + day;
}

function eventFor(game, startTimeMs, nowMs) {
  return {
    type: "pregame-reminder",
    gameId: game.id,
    league: game.league,
    currentStatus: game.status,
    startTimeMs: startTimeMs,
    remainingMs: startTimeMs - nowMs
  };
}

function eligibleEvents(games, leadMinutes, now, todayDate) {
  if (!integer(leadMinutes) || leadMinutes <= 0) return [];
  var source = Array.isArray(games) ? games : [];
  var nowMs = integer(now) && now >= 0 ? now : Date.now();
  var todayDateKey = typeof todayDate === "string" && /^\d{4}-\d{2}-\d{2}$/.test(todayDate)
    ? todayDate : localDateKey(nowMs);
  var leadTimeMs = leadMinutes * 60000;

  var seen = Object.create(null);
  var events = [];
  for (var i = 0; i < source.length; i++) {
    var game = source[i];
    if (!isRecord(game) || game.isValid !== true || typeof game.id !== "string"
        || !game.id.trim() || seen[game.id] || game.status !== "scheduled"
        || typeof game.startTime !== "string") continue;

    var startTimeMs = Date.parse(game.startTime);
    if (!isFinite(startTimeMs) || startTimeMs <= nowMs
        || startTimeMs - nowMs > leadTimeMs
        || localDateKey(startTimeMs) !== todayDateKey) continue;

    seen[game.id] = true;
    events.push(eventFor(game, startTimeMs, nowMs));
  }
  return events;
}
