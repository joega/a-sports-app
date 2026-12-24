.pragma library
.import "DateModel.js" as Dates

// Adapted from Sportray's CloseGamePolicy (see scores/Sportray-LICENSE.txt).
// A regulation countdown must be explicit. Never estimate it from start time.
function lateCountdown(game, regulation, minutes) {
    if (game.period !== regulation)
        return game.period > regulation;
    const clock = /^(?:(\d{1,2}):([0-5]\d(?:\.\d)?)|([0-5]?\d\.\d))$/.exec(game.clock);
    if (!clock) return false;
    const seconds = clock[3] ? Number(clock[3]) : Number(clock[1]) * 60 + Number(clock[2]);
    return seconds <= minutes * 60;
}

function isClose(game) {
    if (game.status !== "live" || !Number.isInteger(game.period) || game.period < 1
            || !Number.isInteger(game.awayScore) || !Number.isInteger(game.homeScore)
            || game.awayScore < 0 || game.homeScore < 0)
        return false;
    const margin = Math.abs(game.awayScore - game.homeScore);
    switch (game.league) {
    case "mlb":
        return margin <= 1 && game.period >= 8;
    case "nhl":
        return margin <= 1 && lateCountdown(game, 3, 5);
    case "nfl":
    case "college-football":
        return margin <= 8 && lateCountdown(game, 4, 5);
    case "nba":
    case "mens-college-basketball":
        return margin <= 5 && lateCountdown(game, game.league === "nba" ? 4 : 2, 3);
    case "eng.1":
    case "usa.1": {
        // ESPN displays elapsed minutes, including stoppage as 90'+3'.
        const elapsed = /^(\d{1,3})['’]?(?:\+\d{1,2}['’]?)?$/.exec(game.clock);
        return margin <= 1 && game.period >= 2 && !!elapsed
            && Number(elapsed[1]) >= 75 && Number(elapsed[1]) <= 120;
    }
    default:
        return false;
    }
}

function detect(previous, game, today) {
    if (!previous || !isClose(game) || isClose(previous)
            || Dates.localDateKey(Date.parse(game.startTime)) !== today)
        return null;
    return {type: "close-game", gameId: game.id, league: game.league,
        currentStatus: game.status, awayScore: game.awayScore, homeScore: game.homeScore};
}
