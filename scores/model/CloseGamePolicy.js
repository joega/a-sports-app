.pragma library
.import "DateModel.js" as Dates

// Adapted from Sportray's CloseGamePolicy (see scores/Sportray-LICENSE.txt).
// TransitionDetector has already validated the identity and nullable scores.
function isClose(game) {
    return (game.status === "live" || game.status === "intermission")
        && game.awayScore !== null && game.homeScore !== null
        && Math.abs(game.awayScore - game.homeScore) <= 1;
}

function detect(previous, game, today) {
    if (!previous || !isClose(game) || isClose(previous)
            || Dates.localDateKey(Date.parse(game.startTime)) !== today)
        return null;
    return {type: "close-game", gameId: game.id, league: game.league,
        currentStatus: game.status, awayScore: game.awayScore, homeScore: game.homeScore};
}
