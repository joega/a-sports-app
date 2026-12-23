import QtQuick
import QtTest
import "../../ui/GameIdentity.js" as Identity

TestCase {
    name: "GameIdentity"

    function game(id, start = 1700000000000, day = "20231114") {
        return {id, providerId: id, a: "mlb:2", b: "mlb:10", gameDay: day, start}
    }

    function slate(...rows) {
        const games = {}
        for (const row of rows)
            games[row.id] = row
        return games
    }

    function test_feedbackStaysWithOneGame() {
        const first = game("mlb:101")
        const second = game("mlb:102", first.start + 14400000)
        const saved = Identity.key(first.id, slate(first, second))
        const rows = [{game:saved, station:"wfan", reason:"region", expires:100}]
        compare(Identity.broadcastFlags(first, slate(first, second), rows, 1), {wfan:"region"})
        compare(Identity.broadcastFlags(second, slate(first, second), rows, 1), {})
        compare(Identity.broadcastFlags(first, slate(first), rows, 100), {})
        const replacement = game("mlb:201")
        compare(Identity.broadcastFlags(replacement, slate(replacement), rows, 1), {})
        rows[0].game = Identity.key(first.id, slate(first))
        compare(Identity.broadcastFlags(replacement, slate(replacement), rows, 1), {wfan:"region"})
    }

    function test_simpleKeys() {
        for (const id of ["nhl:1", "mlb-bos-nyy"]) {
            compare(Identity.key(id, {}), id)
            compare(Identity.matchingKeys(id, {}, ["other", id]), [id])
        }
    }

    function test_restart() {
        const original = game("mlb:111")
        const saved = Identity.key(original.id, slate(original))
        verify(/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(saved))
        const next = game("mlb:222")
        compare(Identity.matchingKeys(next.id, slate(next), [saved]), [saved])
        compare(Identity.matchingKeys(next.id, slate(next), [next.id, saved]), [next.id])
        next.start += 3600000
        compare(Identity.matchingKeys(next.id, slate(next), [saved]), [])
        compare(Identity.matchingKeys(next.id, slate(next), [saved], true), [saved])
        next.gameDay = "20231115"
        compare(Identity.matchingKeys(next.id, slate(next), [saved], true), [])
        next.gameDay = original.gameDay
        next.b = "mlb:24"
        compare(Identity.matchingKeys(next.id, slate(next), [saved], true), [])
    }

    function test_publishedAndRawIdsSurviveReschedule() {
        const old = game("mlb:111")
        old.providerId = "mlb:222"
        const saved = Identity.key(old.id, slate(old))
        for (const id of [old.id, old.providerId]) {
            const next = game(id, 0, "20231115")
            compare(Identity.matchingKeys(id, slate(next), [saved]), [saved])
        }
    }

    function test_unknownOrConflictingStart() {
        const first = game("mlb:111", 0)
        const next = game("mlb:222", 0)
        const saved = Identity.key(first.id, slate(first))
        compare(Identity.matchingKeys(next.id, slate(next), [saved]), [])
        compare(Identity.matchingKeys(next.id, slate(next), [saved], true), [saved])

        const current = game("mlb:333")
        const candidates = ["mlb:444", "mlb:555"].map(id => Identity.key(id, slate(game(id))))
        compare(Identity.matchingKeys(current.id, slate(current), candidates), [])
        compare(Identity.matchingKeys(current.id, slate(current), candidates, true), candidates)
    }

    function test_doubleheader() {
        const first = game("mlb:111")
        const second = game("mlb:112", first.start + 14400000)
        const pair = slate(first, second)
        const saved = Identity.key(first.id, pair)
        compare(Identity.matchingKeys(second.id, pair, [saved], true), [])
        compare(Identity.matchingKeys(first.id, pair, [saved]), [saved])

        const a = game("mlb:221")
        const b = game("mlb:222", second.start)
        const next = slate(a, b)
        compare(Identity.matchingKeys(a.id, slate(a), [saved]), [])
        const single = Identity.key(first.id, slate(first))
        compare(Identity.matchingKeys(a.id, next, [single]), [])
        for (const row of [a, b]) {
            compare(Identity.matchingKeys(row.id, next, [saved]), [])
            compare(Identity.matchingKeys(row.id, next, [saved], true), [saved])
        }
        const kept = Identity.afterReveal(a.id, next, [saved, "nhl:7"])
        compare(Identity.matchingKeys(a.id, next, kept, true), [])
        compare(Identity.matchingKeys(b.id, next, kept, true), [Identity.key(b.id, next)])
        compare(Identity.afterReveal(b.id, next, kept), ["nhl:7"])
    }
}
