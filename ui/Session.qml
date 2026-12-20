import QtQuick

// One selection and one transport for all windows and pages. Navigation is
// independent of tuning, so a new matchup never interrupts the current audio.
QtObject {
    id: session
    objectName: "session"
    required property string initialView
    required property QtObject catalog
    required property QtObject player

    property string gameId: initialView === "hockey" ? catalog.hockey : catalog.baseball
    property string stationId: catalog.startingStation(initialView)
    readonly property var game: catalog.games[gameId]
    readonly property var station: catalog.stations[stationId]
    readonly property bool hockey: game.league === "NHL"
    readonly property string alternateGameId: hockey ? catalog.baseball : catalog.hockey
    readonly property var following: hockey ? catalog.winter : catalog.summer
    property var hiddenGames: []
    readonly property bool hiddenScore: hiddenGames.includes(gameId)
    property var favorites: catalog.stationIds.slice()
    readonly property var featuredStations: catalog.featuredStations.filter(id => favorites.includes(id))

    readonly property bool playing: player.playing
    readonly property real volume: player.volume
    property real lastVolume: 0.68
    readonly property int delay: player.delay

    function toggleScore() {
        hiddenGames = hiddenScore ? hiddenGames.filter(id => id !== gameId) : hiddenGames.concat([gameId]);
    }
    function toggleFavorite(id) {
        favorites = favorites.includes(id) ? favorites.filter(v => v !== id) : favorites.concat([id]);
    }
    function toggleMute() {
        if (volume > 0) {
            lastVolume = volume;
            player.setVolume(0);
        } else {
            player.setVolume(lastVolume);
        }
    }
    function tune(id) {
        if (!catalog.stationIds.includes(id))
            return;
        stationId = id;
        player.goLive();
    }
    function stepStation(step) {
        const choices = catalog.stationIds;
        tune(choices[(choices.indexOf(stationId) + step + choices.length) % choices.length]);
    }
}
