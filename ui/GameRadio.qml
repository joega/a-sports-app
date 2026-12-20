import QtQuick
import "GameIdentity.js" as Identity
import "../scores/model/SpoilerPresentation.js" as Spoilers

// Listening, changing the featured game and revealing a result are independent.
// Only an explicit pairing links future transport actions to a game.
QtObject {
    id: radio
    required property QtObject owner
    readonly property var catalog: owner.catalog
    readonly property var games: owner.liveMode ? catalog.games : ({})
    property string pairingId: ""
    property string linkedKey: ""
    property var teamStations: ({})
    property var overrides: ({})
    property var protectedGames: []
    property bool spoilerMode: false
    property var revealed: []

    function restore(prefs) {
        teamStations = prefs.teamStations ?? {};
        overrides = prefs.gameStations ?? {};
        protectedGames = Array.from(prefs.protectedGames ?? []);
        spoilerMode = prefs.spoilerMode ?? false;
    }

    // These are the only game rows consumed by live score displays. A reveal
    // under global spoiler mode is private to this session, as in Sportray.
    readonly property var rows: {
        const result = {};
        for (const id of Object.keys(games)) {
            const hidden = Spoilers.isHidden(spoilerMode, revealed, id)
                || Identity.matchingKeys(id, games, protectedGames, true).length > 0;
            result[id] = hidden ? Spoilers.matchup(games[id]) : games[id];
        }
        return result;
    }
    function protectedGame(id) {
        return !!rows[id]?.masked;
    }
    function toggleSpoilerMode() {
        revealed = [];
        spoilerMode = !spoilerMode;
        owner.save({spoilerMode});
    }
    function protect(key) {
        if (!key)
            return;
        // This can arrive while browsing a different day or during an outage.
        revealed = revealed.filter(id => !Identity.matchingKeys(id, games, [key], true).length);
        if (!protectedGames.includes(key)) {
            protectedGames = protectedGames.concat(key);
            owner.save({protectedGames});
        }
    }
    function toggleScore(id) {
        if (!games[id])
            return;
        if (!protectedGame(id)) {
            protect(Identity.key(id, games));
            return;
        }
        const next = Identity.afterReveal(id, games, protectedGames);
        if (next.length !== protectedGames.length || next.some((key, i) => key !== protectedGames[i])) {
            if (!owner.save({protectedGames: next}))
                return;
            protectedGames = next;
        }
        if (spoilerMode && !revealed.includes(id))
            revealed = Spoilers.toggleReveal(revealed, id);
    }
    readonly property var gameStations: {
        const result = {};
        const keys = Object.keys(overrides);
        for (const id of Object.keys(games)) {
            const key = Identity.matchingKeys(id, games, keys)[0];
            if (key)
                result[id] = overrides[key];
        }
        return result;
    }
    function recommendedStation(id) {
        const game = games[id];
        if (!game)
            return "";
        // Respect favorite order when both teams have stations. For other
        // matchups resolve a tie in favor of the home team.
        const candidates = catalog.favoriteTeams.filter(t => t === game.a || t === game.b);
        return [gameStations[id], ...candidates.concat([game.b, game.a]).map(t => teamStations[t])]
            .find(station => catalog.stationIds.includes(station)) || "";
    }
    function withoutOverride(id) {
        const copy = Object.assign({}, overrides);
        for (const key of Identity.matchingKeys(id, games, Object.keys(overrides)))
            delete copy[key];
        return copy;
    }
    function clearStationPreference(key, forTeam) {
        if (forTeam) {
            const copy = Object.assign({}, teamStations);
            delete copy[key];
            if (owner.save({teamStations: copy}))
                teamStations = copy;
        } else {
            const copy = withoutOverride(key);
            if (owner.save({gameStations: copy}))
                overrides = copy;
        }
    }
    function listen(id, station, scope, fromStart) {
        const game = games[id];
        if (!game || !catalog.stationIds.includes(station) || !["game", game.a, game.b].includes(scope))
            return false;
        const key = Identity.key(id, games);
        const nextGames = withoutOverride(id);
        const nextTeams = Object.assign({}, teamStations);
        if (scope === "game")
            nextGames[key] = station;
        else
            nextTeams[scope] = station;
        const reuse = owner.player.stationId === station && owner.player.canSeek;
        const hide = fromStart || (reuse && (owner.player.state === "paused" || owner.player.delay > 0));
        const nextProtected = hide && !protectedGames.includes(key) ? protectedGames.concat(key) : protectedGames;
        // Do not tune if the preference and protection cannot be saved together.
        if (!owner.save({teamStations: nextTeams, gameStations: nextGames,
                         protectedGames: nextProtected, stationId: station, gameId: id}))
            return false;
        overrides = nextGames;
        teamStations = nextTeams;
        protectedGames = nextProtected;
        linkedKey = key;
        catalog.pinned = id;
        owner.stationId = station;
        // Reopening the same stream would discard Yakker's rewind history.
        if (!reuse)
            owner.player.tune(station);
        else if (owner.player.state === "paused")
            owner.player.togglePlayback();
        return true;
    }
}
