.import "EspnProvider.js" as Espn
.import "../model/EventTiming.js" as Timing

function id(value) {
  if (typeof value !== "string" && typeof value !== "number") return "";
  return /^[1-9][0-9]{0,14}$/.test(String(value)) ? String(value) : "";
}

function url(game) {
  var league = game?.league;
  var meta = Espn.metadataFor(league);
  var event = id(game?.providerGameId);
  if (!event || !meta || meta.id !== league) return "";
  // LiveScores preserves an MLB game's app ID when switching providers.
  if (league === "mlb" ? game.venueProvider !== "espn"
      : game.id != null && game.id !== league + ":" + event) return "";
  return Espn.ESPN_BASE_URL + "/" + meta.sport + "/" + meta.slug + "/summary?event=" + event;
}

function clean(value, limit) {
  if (typeof value === "number" && isFinite(value)) return String(value);
  return typeof value === "string" ? value.slice(0, limit).replace(/\s+/g, " ").trim() : "";
}

function list(value, limit) {
  return Array.isArray(value) && value.length <= limit ? value : [];
}

function sideOf(ids, team) {
  var key = id(team?.id);
  return key === ids.away ? "away" : key === ids.home ? "home" : "";
}

function match(game, header) {
  if (!url(game) || id(header?.id) !== id(game.providerGameId)
      || header.league?.slug !== game.league) return null;
  var competitions = list(header.competitions, 1);
  var competition = competitions[0];
  if (id(competition?.id) !== id(header.id)) return null;
  var ids = {away: id(game.awayTeam?.providerTeamId), home: id(game.homeTeam?.providerTeamId)};
  if (!ids.away || !ids.home || ids.away === ids.home) return null;
  var teams = list(competition.competitors, 2);
  if (teams.length !== 2 || teams[0]?.homeAway === teams[1]?.homeAway) return null;
  for (var entry of teams) {
    var side = sideOf(ids, entry?.team);
    if (!side || side !== entry.homeAway || (entry.id != null && id(entry.id) !== ids[side])) return null;
  }
  return ids;
}

function teamStats(teams, ids, league) {
  var rows = [];
  var sides = {};
  for (var team of list(teams, 2)) {
    var side = sideOf(ids, team?.team);
    if (!side || sides[side]) return [];
    var stats = list(team.statistics, 96);
    if (league === "mlb") {
      var batting = stats.find(s => s?.name === "batting");
      var fields = ["runs", "hits", "RBIs", "homeRuns", "doubles", "triples", "walks",
                    "strikeouts", "stolenBases", "runnersLeftOnBase"];
      stats = list(batting?.stats, 128).filter(s => fields.indexOf(s?.name) !== -1);
    }
    sides[side] = stats;
  }
  if (!sides.away || !sides.home) return [];
  for (var stat of sides.away) {
    var label = clean(stat?.label || stat?.displayName, 60);
    if (!label || !clean(stat.name, 80)) continue;
    var other = sides.home.find(s => s?.name === stat.name);
    var away = clean(stat.displayValue, 24);
    var home = clean(other?.displayValue, 24);
    // ESPN soccer mixes percentages (possession) and fractional rates.
    if (league === "eng.1" || league === "usa.1") {
      if (stat.name === "possessionPct") label = "Possession %";
      else if (/Pct$/.test(stat.name) && /^[01](\.\d+)?$/.test(away) && /^[01](\.\d+)?$/.test(home)) {
        away = String(Math.round(Number(away) * 100));
        home = String(Math.round(Number(home) * 100));
      }
    }
    if (away && home) rows.push({label: label, away: away, home: home});
    if (rows.length === 40) break;
  }
  return rows;
}

function boxPlayers(players, ids, league) {
  var groups = [];
  for (var team of list(players, 2)) {
    var side = sideOf(ids, team?.team);
    if (!side) continue;
    for (var category of list(team.statistics, 16)) {
      var labels = list(category?.labels, 40);
      var group = clean(category?.name || category?.type, 32);
      var columns = labels.slice(0, 6);
      if (league === "nba" || league === "mens-college-basketball") {
        group = "Players";
        columns = ["MIN", "PTS", "REB", "AST", "STL", "BLK"].filter(h => labels.indexOf(h) >= 0);
      } else if (group === "batting") {
        columns = ["AB", "R", "H", "RBI", "HR", "BB"].filter(h => labels.indexOf(h) >= 0);
      }
      if (!group || !columns.length || columns.some(h => !clean(h, 12))) continue;
      var indices = columns.map(h => labels.indexOf(h));
      var rows = [];
      for (var player of list(category.athletes, 128)) {
        var name = clean(player?.athlete?.displayName, 80);
        var stats = list(player?.stats, 40);
        if (!name || player.didNotPlay || stats.length !== labels.length) continue;
        var values = indices.map(i => clean(stats[i], 20) || "–");
        rows.push({name: name, values: values});
        if (rows.length === 40) break;
      }
      group = group.replace(/([a-z])([A-Z])/g, "$1 $2");
      group = group.charAt(0).toUpperCase() + group.slice(1);
      if (rows.length) groups.push({side: side, group: group, headers: columns.map(h => clean(h, 12)), rows: rows});
    }
  }
  return groups;
}

function soccerPlayers(rosters, ids) {
  var groups = [];
  var fields = ["totalGoals", "goalAssists", "totalShots", "shotsOnTarget", "yellowCards", "redCards"];
  for (var team of list(rosters, 2)) {
    var side = sideOf(ids, team?.team);
    if (!side) continue;
    var rows = [];
    for (var player of list(team.roster, 48)) {
      var name = clean(player?.athlete?.displayName, 80);
      if (!name || (!player.starter && !player.subbedIn)) continue;
      var stats = list(player.stats, 64);
      var values = fields.map(field => clean(stats.find(s => s?.name === field)?.displayValue, 12) || "–");
      if (values.some(v => v !== "–")) rows.push({name: name, values: values});
    }
    if (rows.length) groups.push({side: side, group: "Players", headers: ["G", "A", "SH", "SOT", "YC", "RC"], rows: rows});
  }
  return groups;
}

function periodLabel(period, league) {
  var n = period?.number;
  if (!Number.isInteger(n) || n < 1 || n > 99) return "";
  if (league === "mlb") {
    if (!["Top", "Bottom", "Mid", "End"].includes(period.type)) return "";
    return period.type + " " + n;
  }
  var halves = league === "eng.1" || league === "usa.1" || league === "mens-college-basketball";
  var regular = halves ? 2 : 4;
  if (n <= regular) return (halves ? "H" : "Q") + n;
  if (league === "eng.1" || league === "usa.1") return n === 5 ? "Pens" : "ET" + (n - 2);
  return "OT" + (n - regular);
}

function chapterLabel(period, league) {
  // Between-inning notices are not additional halves.
  if (league === "mlb" && !["Top", "Bottom"].includes(period?.type)) return "";
  return periodLabel(period, league);
}

function score(value) {
  var s = clean(value, 8);
  return /^\d{1,3}$/.test(s) ? s : "";
}

// Play IDs can be 19 digits. Never round them through JS numbers.
function playId(value) {
  if (typeof value === "number" && !Number.isSafeInteger(value)) return "";
  if (typeof value !== "number" && typeof value !== "string") return "";
  return /^[1-9]\d{0,23}$/.test(String(value)) ? String(value) : "";
}

// NFL summaries can repeat a placeholder wallclock across several quarters.
// Retain simultaneous plays within a period, but discard ambiguous times and
// conflicting IDs before joining football scoring rows to their drive plays.
function timingIndex(source, league) {
  var byId = {}, periods = {};
  for (var entry of source) {
    var play = entry?.play || entry;
    var ms = Timing.utc(play?.wallclock);
    if (!ms) continue;
    var chapter = chapterLabel(play.period, league);
    if (chapter) {
      if (periods[ms] === undefined) periods[ms] = chapter;
      else if (periods[ms] !== chapter) periods[ms] = null;
    }
    var key = playId(play.id);
    if (!key) continue;
    if (byId[key] === undefined) byId[key] = {ms, chapter};
    else if (byId[key]?.ms !== ms || byId[key]?.chapter !== chapter) byId[key] = null;
  }
  return {byId, periods};
}

// Feeds are chronological. Don't sort game clocks, which count in both directions.
function events(source, ids, league, scoringOnly, limit, index, starts) {
  var result = [], seen = {};
  for (var i = source.length - 1; i >= 0 && (starts || result.length < limit); --i) {
    var entry = source[i];
    var play = entry?.play || entry;
    var text = clean(entry?.text || play?.text || play?.shortText, 500);
    if (!text || (scoringOnly && play.scoringPlay !== true)) continue;
    var key = playId(play.id);
    // Soccer commentary can describe both sides of a foul with one play ID.
    var row = entry.play && entry.text ? key + ":" + text : key;
    if (key && seen[row]) continue;
    if (key) seen[row] = true;
    var chapter = chapterLabel(play.period, league);
    var match = index.byId[key];
    var ms = Timing.utc(play.wallclock);
    if (match === null || (match && ((chapter && match.chapter && chapter !== match.chapter)
        || (ms && ms !== match.ms)))) ms = undefined;
    else if (play.wallclock == null && match) ms = match.ms;
    if (index.periods[ms] === null) ms = undefined;
    if (starts) Timing.include(starts, chapter, ms);
    if (result.length >= limit) continue;
    var away = score(play.awayScore);
    var home = score(play.homeScore);
    var event = {period: periodLabel(play.period, league),
                 time: clean(entry.time?.displayValue || play.clock?.displayValue, 16),
                 side: sideOf(ids, play.team || entry.team), text: text,
                 score: away && home ? away + "–" + home : ""};
    if (play.scoringPlay === true) event.scoring = true;
    if (chapter) event.chapter = chapter;
    if (ms) event.atMs = ms;
    result.push(event);
  }
  return result;
}

function drivePlays(drives) {
  var all = list(drives?.previous, 96).slice();
  var current = drives?.current;
  if (current) {
    if (current.id && current.id === all[all.length - 1]?.id) all.pop();
    all.push(current);
  }
  var plays = [];
  for (var drive of all) {
    for (var play of list(drive?.plays, 128)) {
      if (play) plays.push({play: play, team: drive.team});
    }
  }
  return plays;
}

function parse(game, payload) {
  var ids = match(game, payload?.header);
  if (!ids) return null;
  var league = game.league;
  var soccer = league === "eng.1" || league === "usa.1";
  var plays = list(soccer ? payload.commentary : payload.plays, 4096);
  if (!plays.length && (league === "nfl" || league === "college-football"))
    plays = drivePlays(payload.drives);
  var scoring = list(payload.scoringPlays, 512);
  var keyEvents = list(payload.keyEvents, 1024);
  var source = plays.length ? plays : keyEvents;
  var index = timingIndex(source, league), starts = {};
  var report = {
    stats: teamStats(payload.boxscore?.teams, ids, league),
    players: soccer ? soccerPlayers(payload.rosters, ids) : boxPlayers(payload.boxscore?.players, ids, league),
    scoring: events(scoring.length ? scoring : soccer && keyEvents.length ? keyEvents : plays,
                    ids, league, !scoring.length, 50, index),
    plays: events(source, ids, league, false, 80, index, starts),
    chapters: Timing.chapters(starts)
  };
  return report.stats.length || report.players.length || report.scoring.length || report.plays.length ? report : null;
}
