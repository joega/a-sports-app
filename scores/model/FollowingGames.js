.pragma library

// A date can be missing from the cache until its first response. Only
// block empty-result feedback for leagues included in this particular view.
function checking(ids, statuses) {
    return ids.some(id => !statuses[id] || statuses[id].state === "loading")
}

function select(games, favorites, watches, followed) {
    // Rank each game once, even when both opponents are favorites.
    const ranks = new Map(favorites.map((id, index) => [id, index]))
    const watched = new Set(watches.map(entry => entry.gameId))
    function rank(game) {
        const leagueRank = followed.indexOf(game.league)
        return Math.min(ranks.get(game.awayTeam.id) ?? Infinity, ranks.get(game.homeTeam.id) ?? Infinity,
            watched.has(game.id) ? favorites.length : Infinity,
            leagueRank < 0 ? Infinity : favorites.length + 1 + leagueRank)
    }
    return games.map((game, index) => ({game, index, rank: rank(game)}))
        .filter(item => item.rank < Infinity)
        .sort((a, b) => a.rank - b.rank || a.index - b.index)
        .map(item => item.game)
}

// Detached windows and the ticker work from matchup fields. Keep their
// input order for ties without reading provider state or scores.
function selectRows(ids, rows, favorites, watches, followed) {
    const games = ids.map(id => ({
        id, league: rows[id].league.toLowerCase(),
        awayTeam: {id: rows[id].a}, homeTeam: {id: rows[id].b}
    }))
    return select(games, favorites, Object.keys(watches).map(gameId => ({gameId})), followed)
        .map(game => game.id)
}

// Scores keeps the complete slate and the original order within each rank.
function favoritesFirst(ids, rows, favorites) {
    if (!favorites.length)
        return ids
    const ranks = new Map(favorites.map((id, index) => [id, index]))
    return ids.map((id, index) => {
        const game = rows[id]
        return {id, index, rank: Math.min(ranks.get(game.a) ?? favorites.length,
            ranks.get(game.b) ?? favorites.length)}
    }).sort((a, b) => a.rank - b.rank || a.index - b.index).map(item => item.id)
}
