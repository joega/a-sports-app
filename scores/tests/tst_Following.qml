import QtQuick
import QtTest
import "qrc:/scores/model/FollowingGames.js" as Following
import "qrc:/scores/model/WatchPolicy.js" as Policy

TestCase {
    name: "Following"
    function test_checkingOnlyVisibleLeagues() {
        const statuses = {mlb: {state: "loading"}, nhl: {state: "fresh"}, nba: {state: "paused"}}
        verify(Following.checking(["mlb", "nhl"], statuses))
        verify(Following.checking(["nfl"], statuses))
        verify(!Following.checking(["nhl", "nba"], statuses))
        verify(!Following.checking([], statuses))
    }
    function test_selection() {
        const nhl = {id: "nhl:1", league: "nhl", awayTeam:{id:"nhl:6"}, homeTeam:{id:"nhl:10"}}
        const watched = {id:"nhl:2", league:"nhl",awayTeam:{id:"nhl:1"},homeTeam:{id:"nhl:2"}}
        const mlb = {id:"mlb:3", league:"mlb",awayTeam:{id:"mlb:2"},homeTeam:{id:"mlb:10"}}
        const games = [mlb,watched,nhl]
        compare(Following.select(games,["nhl:6","nhl:10"],[{gameId:"nhl:2"}],["mlb","nhl"]),
            [nhl,watched,mlb])
        compare(Following.select(games,[],[],[]),[])
    }
    function test_scoresFavoriteOrder() {
        const ids = ["other", "second", "both", "last", "first"]
        const rows = {other: {a: "x", b: "y"}, second: {a: "b", b: "x"},
            both: {a: "b", b: "a"}, last: {a: "z", b: "x"}, first: {a: "a", b: "y"}}
        compare(Following.favoritesFirst(ids, rows, ["a", "b"]), ["both", "first", "second", "other", "last"])
        compare(Following.favoritesFirst(ids, rows, ["b", "a"]), ["second", "both", "first", "other", "last"])
        compare(Following.favoritesFirst(ids, rows, []), ["other", "second", "both", "last", "first"])
    }
    function test_watchExpiry() {
        const now = Date.now()
        const key = "nhl:123"
        const game = {id:key,status:"scheduled"}
        const watches = {[key]:now + Policy.HARD_MAX_AGE_MS}
        const games = {[key]:game}
        verify(Policy.canWatch(game, {}))
        verify(Policy.normalizeWatches(watches,now,games) === watches)
        game.status = "final"
        verify(!Policy.canWatch(game, {}))
        verify(Policy.canWatch(game, watches))
        const shortened = Policy.normalizeWatches(watches,now,games)
        compare(shortened[key],now + 6 * 3600000)
        verify(Policy.normalizeWatches(shortened,now + 1000,games) === shortened)
        compare(Policy.normalizeWatches(shortened,shortened[key],games),{})
    }
}
