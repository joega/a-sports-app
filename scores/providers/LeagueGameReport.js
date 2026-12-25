.import "MlbStatsProvider.js" as Mlb
.import "../model/EventTiming.js" as Timing

// Request only game stats and at-bat summaries, excluding individual pitches.
var MLB_FIELDS = "gamePk,liveData,boxscore,teams,team,id,teamStats,players,person,fullName,stats,"
  + "batting,pitching,fielding,batters,pitchers,runs,hits,errors,atBats,homeRuns,rbi,baseOnBalls,"
  + "strikeOuts,inningsPitched,earnedRuns,numberOfPitches,plays,allPlays,result,description,"
  + "awayScore,homeScore,about,isScoringPlay,inning,halfInning,atBatIndex,startTime,endTime,away,home";

function id(value) {
  return (typeof value === "number" || typeof value === "string") && /^[1-9]\d{0,9}$/.test(value)
    ? String(value) : "";
}

function url(game, kind) {
  // The published game.id may survive a switch between ESPN and StatsAPI.
  var key = id(game?.providerGameId);
  if (!key || (kind !== "box" && kind !== "plays")) return "";
  if (game.league === "nhl" && (game.id == null || game.id === "nhl:" + key))
    return "https://api-web.nhle.com/v1/gamecenter/" + key + (kind === "box" ? "/boxscore" : "/play-by-play");
  if (game.league === "mlb" && game.venueProvider === "mlb-stats")
    return "https://statsapi.mlb.com/api/v1.1/game/" + key + "/feed/live?fields=" + MLB_FIELDS;
  return "";
}

function clean(value) {
  return typeof value === "string" ? value.slice(0, 320).replace(/\s+/g, " ").trim() : "";
}

function cell(value) {
  if (typeof value === "number" && Number.isInteger(value) && Math.abs(value) < 100000) return String(value);
  return typeof value === "string" && /^\d{1,3}[:.]\d{1,2}$/.test(value) ? value : "—";
}

function stat(report, label, away, home) {
  if (cell(away) !== "—" || cell(home) !== "—")
    report.stats.push({label, away: cell(away), home: cell(home)});
}

function group(report, side, title, headers, keys, players) {
  var rows = [];
  for (var player of players) {
    var values = keys.map(key => cell(player?.[key]));
    if (player?.name && values.some(value => value !== "—")) rows.push({name: player.name, values});
  }
  if (rows.length) report.players.push({side, group: title, headers, rows});
}

function hockeyBox(report, data) {
  stat(report, "Shots on goal", data.awayTeam.sog, data.homeTeam.sog);
  var totals = {away: {}, home: {}};
  var categories = {hits: "Hits", blockedShots: "Blocked shots", giveaways: "Giveaways",
                    takeaways: "Takeaways", powerPlayGoals: "Power-play goals"};
  for (var side of ["away", "home"]) {
    var team = data.playerByGameStats?.[side + "Team"];
    if (!team) continue;
    var skaters = [];
    for (var position of ["forwards", "defense", "goalies"]) {
      var list = team[position];
      if (!Array.isArray(list) || list.length > 32) continue;
      var players = list.map(p => p && typeof p === "object" && !Array.isArray(p)
        ? Object.assign({}, p, {name: clean(p.name?.default)}) : {});
      if (position === "goalies")
        group(report, side, "Goalies", ["SA", "SV", "GA", "TOI"],
              ["shotsAgainst", "saves", "goalsAgainst", "toi"], players);
      else {
        group(report, side, position === "forwards" ? "Forwards" : "Defense",
              ["G", "A", "PTS", "+/−", "SOG", "TOI"],
              ["goals", "assists", "points", "plusMinus", "sog", "toi"], players);
        skaters = skaters.concat(players);
      }
    }
    // Never turn an incomplete roster or missing stat into an apparent zero.
    if (!team.forwards?.length || !team.defense?.length || skaters.length !== team.forwards.length + team.defense.length)
      continue;
    for (var key in categories) {
      if (skaters.every(p => Number.isInteger(p[key]) && p[key] >= 0))
        totals[side][key] = skaters.reduce((n, p) => n + p[key], 0);
    }
  }
  for (var key in categories) stat(report, categories[key], totals.away[key], totals.home[key]);
}

function baseballBox(report, teams) {
  var away = teams.away.teamStats, home = teams.home.teamStats;
  var categories = {runs: "Runs", hits: "Hits", homeRuns: "Home runs", baseOnBalls: "Walks", strikeOuts: "Strikeouts"};
  for (var key in categories) stat(report, categories[key], away?.batting?.[key], home?.batting?.[key]);
  stat(report, "Errors", away?.fielding?.errors, home?.fielding?.errors);
  stat(report, "Pitches", away?.pitching?.numberOfPitches, home?.pitching?.numberOfPitches);
  for (var side of ["away", "home"]) {
    var team = teams[side];
    for (var role of ["batters", "pitchers"]) {
      if (!Array.isArray(team[role]) || team[role].length > 64) continue;
      var batting = role === "batters";
      var players = [];
      for (var number of team[role]) {
        var player = team.players?.["ID" + id(number)];
        if (!id(number) || id(player?.person?.id) !== id(number)) continue;
        var stats = player.stats?.[batting ? "batting" : "pitching"];
        if (stats && typeof stats === "object" && !Array.isArray(stats))
          players.push(Object.assign({}, stats, {name: clean(player.person.fullName)}));
      }
      if (batting)
        group(report, side, "Batting", ["AB", "R", "H", "RBI", "BB", "K"],
              ["atBats", "runs", "hits", "rbi", "baseOnBalls", "strikeOuts"], players);
      else
        group(report, side, "Pitching", ["IP", "H", "ER", "BB", "K", "P"],
              ["inningsPitched", "hits", "earnedRuns", "baseOnBalls", "strikeOuts", "numberOfPitches"], players);
    }
  }
}

function addPlay(report, period, time, side, text, scoring, result, atMs) {
  var score = scoring && Number.isInteger(result.awayScore) && Number.isInteger(result.homeScore)
    ? cell(result.awayScore) + "–" + cell(result.homeScore) : "";
  var event = {period, time, side, text, score, chapter: period};
  if (scoring) event.scoring = true;
  if (atMs) event.atMs = atMs;
  if (report.plays.length < 80) report.plays.push(event);
  if (scoring && report.scoring.length < 50) report.scoring.push(event);
}

function baseballPlays(report, list) {
  if (!Array.isArray(list) || list.length > 512) return;
  var starts = {}, seen = {};
  for (var i = list.length - 1; i >= 0; --i) {
    var about = list[i]?.about, result = list[i]?.result;
    var text = clean(result?.description);
    if (!text || !id(about?.inning) || !["top", "bottom"].includes(about.halfInning)) continue;
    var index = about.atBatIndex;
    if (Number.isInteger(index) && index >= 0) {
      if (seen[index]) continue;
      seen[index] = true;
    }
    var start = Timing.utc(about.startTime), end = Timing.utc(about.endTime);
    if (start && end && start > end) start = end = undefined;
    var top = about.halfInning === "top";
    var chapter = (top ? "Top " : "Bot ") + about.inning;
    Timing.include(starts, chapter, start || end);
    addPlay(report, chapter, "", top ? "away" : "home", text, about.isScoringPlay === true,
            result, end || start);
  }
  report.chapters = Timing.chapters(starts);
}

function hockeyPlays(report, data) {
  if (!Array.isArray(data.plays) || data.plays.length > 2048) return;
  var names = {};
  if (Array.isArray(data.rosterSpots)) {
    for (var p of data.rosterSpots.slice(0, 96)) {
      if (id(p?.playerId)) names[p.playerId] = (clean(p.firstName?.default) + " " + clean(p.lastName?.default)).trim();
    }
  }
  var seen = {};
  for (var i = data.plays.length - 1; i >= 0; --i) {
    var play = data.plays[i], d = play?.details || {};
    var desc = play?.periodDescriptor, type = clean(play?.typeDescKey);
    if (!id(desc?.number) || !type) continue;
    var key = id(play.eventId);
    if (key && seen[key]) continue;
    if (key) seen[key] = true;
    var period = desc.periodType === "SO" ? "SO" : desc.periodType === "OT"
      ? (desc.number > 4 ? (desc.number - 3) + "OT" : "OT") : "P" + desc.number;
    var owner = id(d.eventOwnerTeamId);
    var side = owner === id(data.awayTeam.id) ? "away" : owner === id(data.homeTeam.id) ? "home" : "";
    var actor = names[id(d.scoringPlayerId || d.hittingPlayerId || d.committedByPlayerId
      || d.winningPlayerId || d.blockingPlayerId || d.shootingPlayerId || d.playerId)];
    var text = type[0].toUpperCase() + type.slice(1).replace(/-/g, " ");
    if (actor) text += " · " + actor;
    var assists = [names[id(d.assist1PlayerId)], names[id(d.assist2PlayerId)]].filter(Boolean);
    if (assists.length) text += " (assisted by " + assists.join(", ") + ")";
    var detail = clean(d.descKey) || clean(d.reason) || clean(d.shotType);
    if (detail) text += " · " + detail.replace(/-/g, " ");
    if (type === "penalty" && id(d.duration)) text += " (" + d.duration + " min)";
    addPlay(report, period, clean(play.timeInPeriod), side, text, type === "goal", d);
  }
}

function parse(game, payload, kind) {
  if (!url(game, kind) || id(game.awayTeam?.providerTeamId) === id(game.homeTeam?.providerTeamId)) return null;
  var hockey = game.league === "nhl";
  if (id(hockey ? payload?.id : payload?.gamePk) !== id(game.providerGameId)) return null;
  var teams = payload.liveData?.boxscore?.teams;
  for (var side of ["away", "home"]) {
    var key = side + "Team";
    var teamId = hockey ? id(payload[key]?.id) : Mlb.TEAM_IDS_BY_STATS_ID[id(teams?.[side]?.team?.id)];
    if (!teamId || teamId !== id(game[key]?.providerTeamId)) return null;
  }
  var report = {stats: [], players: [], scoring: [], plays: [], chapters: []};
  if (!hockey) {
    baseballBox(report, teams);
    baseballPlays(report, payload.liveData.plays?.allPlays);
  } else if (kind === "box") hockeyBox(report, payload);
  else hockeyPlays(report, payload);
  return report.stats.length || report.players.length || report.plays.length ? report : null;
}
