import QtQuick
import "Fixtures.js" as Data

QtObject {
    readonly property var teams: Data.teams
    readonly property var games: Data.games
    readonly property var stations: Data.stations
    readonly property var stationIds: Object.keys(stations)
    readonly property var featuredStations: ["wbz-fm", "weei-fm", "wscr", "wzgc-fm"]
    readonly property string baseball: "mlb-bos-nyy"
    readonly property string upcoming: "mlb-chc-stl"
    readonly property string hockey: "nhl-bru-tor"
    readonly property var summer: [baseball, "mlb-chc-stl", "mlb-sd-lad"]
    readonly property var winter: [hockey, "nba-cel-det", "nfl-ne-buf"]
    readonly property var allGames: [baseball, hockey].concat(summer.slice(1), winter.slice(1))
    readonly property var standings: ({
            MLB: ["lad", "bos", "nyy", "sd", "chc", "stl"],
            NHL: ["bru", "tor"]
        })
    function startingStation(view) {
        return view === "hockey" ? "wbz-fm" : "weei-fm";
    }
}
