import QtQuick
import "providers/NhlRadioProvider.js" as Hockey
import "providers/GameRadioProvider.js" as Football

// Club pages cover a season. Keep only parsed rows for the reviewed
// clubs in memory, and share the browse queue and provider cooldowns.
QtObject {
    required property var scores
    property var pages: ({})
    property var pending: ({})
    property var retry: ({})

    function sources(games) {
        const result = {}
        for (const game of games) {
            const league = game.league.toLowerCase()
            if (!scores.selected.includes(league) || (scores.day(league) !== game.gameDay
                    && !(scores.keepLive && scores.liveDay(league) === game.gameDay)
                    && !scores.teamFeed.days[league]?.includes(game.gameDay)))
                continue
            const dateKey = scores.iso(game.gameDay)
            const route = {league, dateKey, kind: "club-radio"}
            if (league === "nhl") {
                for (const teamId of [game.a, game.b]) {
                    const club = ({"nhl:29": "CBJ", "nhl:3": "NYR"})[teamId]
                    if (Hockey.supports(club, dateKey))
                        result[teamId] = Object.assign({teamId, club, url: Hockey.buildUrl(club)}, route)
                }
            } else if (league === "nfl") {
                for (const source of Football.sources(league, game.a, game.b))
                    result[source.teamId] = Object.assign(source, route)
            }
        }
        return result
    }

    function sync() {
        const now = scores.nowMs
        const wanted = scores.enabled ? sources(scores.clubDemand) : {}
        for (const [id, page] of Object.entries(pages)) {
            if (!scores.enabled || !scores.selected.includes(page.league) || now >= page.expires || now < page.fetched) {
                const next = Object.assign({}, pages)
                delete next[id]
                pages = next
            }
        }
        for (const id of Object.keys(pending)) {
            if (!wanted[id]) {
                scores.browse.cancel("club:" + id)
                delete pending[id]
            }
        }
        for (const [id, route] of Object.entries(wanted)) {
            if (pages[id] || pending[id] || now < (retry[id] ?? 0))
                continue
            if (scores.browse.enqueue("club:" + id, route, reply => finish(route, reply)))
                pending[id] = route
        }
    }

    function finish(route, reply) {
        const id = route.teamId
        if (pending[id] !== route)
            return
        delete pending[id]
        if (!scores.enabled || !sources(scores.clubDemand)[id])
            return
        const rows = reply.exitCode !== 0 ? null : route.club
            ? Hockey.parsePage(route.club, reply.body) : Football.parse(id, reply.body)
        const now = scores.nowMs
        if (!rows) {
            retry[id] = now + 60000
            return
        }
        delete retry[id]
        pages = Object.assign({}, pages, {[id]: {league: route.league, club: route.club,
            rows, fetched: now, expires: now + 15 * 60000}})
    }

    // Bind only to parsed pages and the slate. Clock ticks must not rebuild
    // the picker. NHL and NFL team pages supply one side independently.
    function matches(slate) {
        const result = []
        for (const page of Object.values(pages)) {
            const games = slate.filter(g => g.league.toLowerCase() === page.league)
            if (page.club) {
                result.push(...Hockey.matchGames(page.club, page.rows, games))
                continue
            }
            for (const row of page.rows) {
                const exact = games.filter(g => g.a === row.a && g.b === row.b && g.start === row.start)
                if (exact.length === 1)
                    result.push(Object.assign({id: exact[0].id}, row))
            }
        }
        return result
    }
}
