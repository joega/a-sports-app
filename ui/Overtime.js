.pragma library

// Consume the live slate even when the user browses another date. Never infer
// a final from a missing game, a postponed game or an incomplete response.
function observation(row, source, now) {
    const id = row.gameId || row.teamGame
    if (!id || row.gameFinal || !row.autoExtend || row.status !== "recording" || !source)
        return null
    const league = id.split(":")[0]
    const health = source.liveStatusByLeague[league]
    if (health?.state !== "fresh" || health.errorCode || !(health.updatedAt > 0)
        || health.updatedAt > now || now - health.updatedAt > 120000
        || health.updatedAt < Date.parse(row.startedAt))
        return null
    const slate = source.cache[league + ":" + health.date]
    if (!slate || slate.incomplete || slate.stale || !slate.hasData)
        return null
    const games = slate.games.filter(g => g.id === id || league + ":" + g.providerGameId === id)
    if (games.length !== 1)
        return null
    const game = games[0]
    const delayed = game.status === "delayed" || (game.status === "postponed"
        && /\bdelay(?:ed)?\b/i.test(game.statusDetail || "") && !/postpon|cancel|suspend/i.test(game.statusDetail || ""))
    const state = game.status === "final" ? "final" : delayed ? "delayed"
        : ["live", "intermission"].includes(game.status) ? "live" : ""
    if (!state || (state !== "final" && !(Date.parse(row.captureEnd) - now <= 300000)))
        return null
    return {id:row.id, gameId:id, gameState:state, observedAt:new Date(health.updatedAt).toISOString()}
}
