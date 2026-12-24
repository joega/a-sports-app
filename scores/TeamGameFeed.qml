import QtQuick
import "model/DateModel.js" as Dates
import "model/FreshnessPolicy.js" as Freshness
import "model/TeamSchedulePolicy.js" as Team
import "providers/GlobalCalendarProvider.js" as Calendar

// Recording rules reserve scoreboard dates, never a view or a favorite.
// Read the raw slate so spoiler settings and panel navigation have no effect.
QtObject {
    required property var scores
    readonly property var teams: {
        const result = {}
        if (scores.enabled) {
            for (const id of scores.recordTeams) {
                // College game details can name schools outside the short picker catalog.
                if (typeof id !== "string" || !/^[a-z0-9.-]+:[1-9][0-9]{0,19}$/.test(id)) continue
                const league = id.split(":")[0]
                if (!scores.selected.includes(league)) continue
                if (!["college-football", "mens-college-basketball"].includes(league)
                        && !Team.resolve(id, scores.teamCatalog, scores.selected)) continue
                result[league] = (result[league] ?? []).concat(id)
            }
        }
        return result
    }
    // Use local midnights, including weeks with a daylight-saving transition.
    readonly property int windowDays: 7
    readonly property double until: Dates.parseDateKey(Dates.addDays(scores.today, windowDays)).getTime()
    readonly property var days: {
        const result = {}
        for (const league of Object.keys(teams)) {
            const dates = []
            for (let i = 0; i < windowDays; ++i)
                dates.push(Dates.providerDateKey(Dates.addDays(scores.today, i)))
            if (scores.overnight[league])
                dates.push(scores.overnight[league])
            result[league] = dates
        }
        return result
    }

    // Scheduled slates normally sleep for up to twelve hours. Recheck them
    // for time changes on the same interval as the broadcast listings.
    readonly property int freshMs: 15 * 60000
    function deadline(league, date, item) {
        if (!item) return 0
        if (!days[league]?.includes(date) || item.errorCode) return item.dueAt
        return Math.min(item.dueAt, Date.parse(item.lastSuccessAt) + freshMs)
    }

    // Scoreboards can still display partial information. Never use a
    // truncated or mismatched day as evidence for changing recordings.
    function complete(provider, payload, date, games) {
        if (new Set(games.map(game => game.providerGameId)).size !== games.length)
            return false
        if (provider === "mlb-stats") {
            return payload.dates.length <= 1
                && (payload.totalGames === undefined || payload.totalGames === games.length)
                && payload.dates.every(day => day.date === date
                    && (day.totalGames === undefined || day.totalGames === day.games.length)
                    && day.games.every(g => g.officialDate === undefined || g.officialDate === date))
        }
        if (provider === "nhl")
            return (payload.currentDate === undefined || payload.currentDate === date)
                && payload.games.every(g => g.gameDate === undefined || g.gameDate === date)
        return payload.events.length < Calendar.ESPN_EVENT_CAP
            && (payload.day === undefined || payload.day?.date === date)
    }

    // Notify consumers only on a new response, demand change or expiry.
    readonly property string expired: {
        let result = ""
        for (const [league, dates] of Object.entries(days)) {
            for (const date of dates) {
                const key = league + ":" + date
                const item = scores.cache[key]
                if (!item?.hasData) continue
                const updated = Date.parse(item.lastSuccessAt)
                if (scores.nowMs < updated || scores.nowMs >= updated + freshMs
                        || scores.nowMs >= item.dueAt + Freshness.MIN_STALE_THRESHOLD_MS)
                    result += "|" + key + "|"
            }
        }
        return result
    }
    readonly property var slates: {
        const result = {}
        for (const [league, dates] of Object.entries(days)) {
            result[league] = dates.map(day => {
                const item = scores.cache[league + ":" + day]
                const updatedAt = Date.parse(item?.lastSuccessAt) || 0
                const fresh = !!item?.hasData && !item.stale && !item.errorCode && !item.incomplete
                    && !expired.includes("|" + league + ":" + day + "|")
                const radio = league === "mlb" ? scores.radioCache[day]?.rows ?? [] : []
                return {day, fresh, updatedAt, until, provider: item?.provider ?? "", games: item?.games ?? [], radio}
            })
        }
        return result
    }

    readonly property var radioDates: (slates.mlb ?? []).filter(s => s.fresh && s.games.some(game =>
        teams.mlb.includes(game.awayTeam.id) || teams.mlb.includes(game.homeTeam.id))).map(s => s.day)
}
