import QtQuick
import QtTest
import "../../ui" as Ui
import "../providers/NhlProvider.js" as Nhl
import "../providers/EspnProvider.js" as Espn
import "../providers/MlbStatsProvider.js" as Stats
import "../model/SpoilerPresentation.js" as Spoilers
import "../model/GameDetailModel.js" as Details
import "../../ui/Scenes.js" as Scenes
import "../../ui/SceneCatalog.js" as Catalog
import "../../ui/Fixtures.js" as Data

TestCase {
    name: "Scenes"
    readonly property var boston: Data.stations["weei-fm"]
    readonly property var chicago: Data.stations["wscr"]

    function init() {
        failOnWarning(/.*/)
        Scenes.resolve(null, null, 0, false)
    }

    Component {
        id: sceneFixture
        Item {
            id: app
            property bool highContrast: false
            readonly property bool compact: false
            readonly property var design: ({panelRadius: 20})
            property alias backdrop: deck
            property alias card: pane
            property alias paints: changes
            width: 940
            height: 720
            Ui.SceneBackdrop {
                id: deck
                anchors.fill: parent
                requested: "arena"
                synchronous: true
                motion: true
            }
            Ui.GlassCard { id: pane; width: 420; height: 250 }
            SignalSpy { id: changes; target: pane; signalName: "appearanceChanged" }
        }
    }

    function test_reverseSceneFade() {
        const fixture = createTemporaryObject(sceneFixture, this)
        verify(fixture)
        const deck = fixture.backdrop
        compare(deck.current.resource, "arena/soft-dusk")
        compare(fixture.card.incomingRegion.width, 0)
        const original = deck.current
        deck.synchronous = false
        deck.requested = "boston"
        tryVerify(() => deck.blend > 0.5)
        verify(fixture.card.incomingRegion.width > 0)
        const before = deck.blend
        verify(before < 1)
        const start = original.cardTint
        const end = deck.incoming.cardTint
        fuzzyCompare(fixture.card.fillTint.a, start.a + before * (end.a - start.a), 0.005)
        fuzzyCompare(deck.overlayTint.a, (41 - 24 * before) / 255, 0.005)
        deck.requested = "arena"
        compare(deck.blend, before)
        compare(deck.current, original)
        compare(deck.current.photo.status, Image.Ready)
        compare(deck.incoming.photo.status, Image.Ready)
        tryCompare(deck, "blend", 0)
        compare(deck.current, original)
        compare(deck.incoming.photo.status, Image.Null)
        compare(fixture.card.fillTint, start)
        compare(fixture.card.incomingRegion.width, 0)
    }

    function test_thirdSceneKeepsCurrentBlend() {
        const deck = createTemporaryObject(sceneFixture, this).backdrop
        deck.synchronous = false
        deck.requested = "boston"
        tryVerify(() => deck.blend > 0.05)
        const before = deck.blend
        verify(before < 1)
        deck.requested = "chicago"
        compare(deck.blend, before)
        compare(deck.current.key, "arena")
        compare(deck.incoming.key, "boston")
        deck.requested = "seattle"
        compare(deck.blend, before)
        compare(deck.queuedScene, "seattle")
        tryCompare(deck, "displayed", "seattle")
        tryCompare(deck, "blend", 0)
        compare(deck.queuedScene, "")
        compare(deck.incoming.photo.status, Image.Null)
    }

    function test_cancelQueuedScene() {
        const deck = createTemporaryObject(sceneFixture, this).backdrop
        deck.synchronous = false
        deck.requested = "boston"
        tryVerify(() => deck.blend > 0)
        deck.requested = "chicago"
        deck.requested = "arena"
        compare(deck.queuedScene, "")
        deck.motion = false
        compare(deck.current.key, "arena")
        compare(deck.incoming.photo.status, Image.Null)
    }

    function test_highContrastAndReducedMotion() {
        const fixture = createTemporaryObject(sceneFixture, this)
        const deck = fixture.backdrop
        const card = fixture.card
        fixture.highContrast = true
        compare(card.fillTint.a, 1)
        fixture.paints.clear()
        deck.synchronous = false
        deck.treatment = "monochrome"
        tryVerify(() => deck.blend > 0)
        compare(card.blend, 0)
        compare(card.region.width, 0)
        deck.treatment = "soft-dusk"
        deck.motion = false
        compare(deck.blend, 0)
        compare(deck.current.resource, "arena/soft-dusk")
        compare(deck.incoming.photo.status, Image.Null)
        compare(fixture.paints.count, 0)
        fixture.highContrast = false
        verify(card.region.width > 0)
        compare(card.fillTint, deck.cardTint)
    }

    function test_views() {
        const baseball = Data.games["mlb-bos-nyy"]
        const hockey = Data.games["nhl-bru-tor"]
        compare(Scenes.resolve(baseball, chicago, 0, false), "fenway")
        compare(Scenes.resolve(hockey, boston, 3, false), "boston")
        compare(Scenes.resolve(baseball, chicago, 3, false), "chicago")
        compare(Scenes.resolve(hockey, chicago, 3, true), "chicago")
        compare(Scenes.resolveDemo(hockey, chicago, 3, true), "chicago")
        compare(Scenes.resolveDemo(baseball, chicago, 0, false), "fenway")
        compare(Scenes.resolveDemo(Data.games["mlb-chc-stl"], chicago, 0, false), "baseball")
        compare(Scenes.resolveDemo(hockey, chicago, 3, false), "chicago")
        compare(Scenes.resolve({}, boston, 0, false), "boston")
        compare(Scenes.resolve({}, chicago, 0, false), "chicago")
        compare(Scenes.resolve({}, null, 3, false), "neutral")
    }

    // Use the same extensionless resources as the desktop photo provider.
    Image { id: photo; cache: false; visible: false }

    function test_artwork() {
        const cities = ["atlanta", "baltimore", "boston", "buffalo", "calgary", "charlotte", "chicago", "cincinnati",
            "cleveland", "columbus", "dallas", "denver", "detroit", "dublin", "edmonton", "houston", "indianapolis",
            "jacksonville", "kansas-city", "las-vegas", "london", "los-angeles", "manhattan", "memphis", "miami",
            "milwaukee", "minneapolis", "montreal", "nashville", "new-orleans", "oklahoma-city", "orlando", "ottawa",
            "philadelphia", "phoenix", "pittsburgh", "portland", "raleigh", "sacramento", "salt-lake-city",
            "san-antonio", "san-diego", "san-francisco", "seattle", "st-louis", "tampa", "toronto", "vancouver",
            "washington", "winnipeg"]
        const venues = {"fenway":"baseball", "yankee":"baseball", "united-ice":"arena", "united-court":"basketball"}
        const sports = ["arena", "baseball", "basketball", "football", "soccer"]
        for (const id of cities.concat(Object.keys(venues), sports)) {
            const spec = Catalog.get(id)
            compare(spec.id, id)
            compare(spec.fallback, cities.includes(id) ? "sport" : venues[id] || "neutral", id)
            photo.source = "qrc:/assets/scenes/" + id
            compare(photo.status, Image.Ready, id)
            fuzzyCompare(spec.aspect, photo.sourceSize.width / photo.sourceSize.height, 0.00001, id)
            for (const [w, h, compact] of [[760,560,false], [1400,1120,false], [1920,720,false],
                                             [480,480,true], [360,240,true], [360,640,true]]) {
                const frame = Catalog.crop(spec, w, h, compact)
                verify(frame.x <= 0 && frame.y <= 0, id)
                verify(frame.x + frame.width >= w - 0.001 && frame.y + frame.height >= h - 0.001, id)
                fuzzyCompare(frame.width / frame.height, spec.aspect, 0.00001, id)
            }
        }
        photo.source = ""
        compare(Catalog.get("unknown").id, "neutral")
    }

    function test_sportDefaults() {
        const scenes = {"NHL": "arena", "MLB": "baseball", "NFL": "football",
            "COLLEGE-FOOTBALL": "football", "NBA": "basketball",
            "MENS-COLLEGE-BASKETBALL": "basketball", "ENG.1": "soccer", "USA.1": "soccer"}
        for (const league of Object.keys(scenes)) {
            const game = {id: league + ":321", league}
            compare(Scenes.resolve(game, boston, 0, false), scenes[league])
            compare(Scenes.resolve(game, boston, 3, true), "boston")
            compare(Scenes.resolve(game, boston, 4, false), "boston")
            compare(Scenes.resolve({}, boston, 1, false, league.toLowerCase()), scenes[league])
            compare(Scenes.resolve(Data.games["mlb-bos-nyy"], chicago, 2, false,
                                   league.toLowerCase()), scenes[league])
        }
        compare(Scenes.resolve({league: "OTHER"}, boston, 0, false), "neutral")
    }

    function test_venueUpdates() {
        const game = {id: "mlb:1", league: "MLB", venue: "Fenway Park"}
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.score = "2 – 1"
        game.venue = ""
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.venue = "Yankee Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "yankee")
        game.venue = "Citi Field"
        compare(Scenes.resolve(game, boston, 0, false), "manhattan")
        game.venue = "Unknown park"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = ""
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = "Fenway Park"
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.id = "mlb:2"
        game.venue = null
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_markets() {
        const game = Data.games["mlb-bos-nyy"]
        for (const city of ["New York", "New York, NY", "N.Y.C.", "  New-Yórk City ", "Manhattan"]) {
            const station = {city, country: "U.S.A."}
            compare(Scenes.resolve(game, station, 3, false), "manhattan")
            compare(Scenes.resolve(game, station, 4, false), "manhattan")
            compare(Scenes.resolve(game, station, 4, true), "manhattan")
        }
        compare(Scenes.resolve(null, {city: "New York"}, 3, false), "manhattan")
        compare(Scenes.resolve(null, {city: "Boston", country: "United States"}, 3, false), "boston")
        for (const station of [{city: "Boston", country: "GB"}, {city: "New York", country: "CA"},
                              {city: "New York, TX"}, {city: "York"}, {city: "Cleveland"}, {name: "Boston Radio"}])
            compare(Scenes.resolve(null, station, 4, false), "neutral")
    }

    function test_stationCountries() {
        const game = {id: "nfl:1", league: "NFL", venue: "SoFi Stadium"}
        for (const station of [{city: "Los Angeles", country: "US"}, {city: "L.A.", country: "USA"},
                              {city: "Los Ángeles, CA"}, {city: "Los Angeles, California"}])
            compare(Scenes.resolve(game, station, 3, false), "los-angeles")
        for (const station of [{city: "London", country: "GB"}, {city: "London, England"},
                              {city: "Greater London", country: "United Kingdom"}, {city: "London, U.K."}]) {
            compare(Scenes.resolve(game, station, 4, false), "london")
            compare(Scenes.resolve(game, station, 4, true), "london")
        }
        for (const station of [{city: "London"}, {city: "London", country: "Canada"},
                              {city: "London, ON", country: "GB"}, {city: "LA"},
                              {city: "Los Angeles", country: "MX"}, {city: "Los Angeles, TX"}])
            compare(Scenes.resolve(game, station, 3, false), "neutral")
    }

    function test_batchTwoStations() {
        const game = {id: "mls:1", league: "USA.1", venue: "BMO Field"}
        for (const [city, country, scene] of [
            ["Dallas–Fort Worth", "US", "dallas"], ["Dallas, Texas", "USA", "dallas"],
            ["Ft. Worth, TX", "", "dallas"], ["DFW", "United States", "dallas"],
            ["Toronto", "CA", "toronto"], ["Toronto, Ontario", "CAN", "toronto"],
            ["Toronto, ON", "Canada", "toronto"], ["Atlanta", "US", "atlanta"],
            ["Philadelphia", "US", "philadelphia"], ["Philadelphia, PA", "", "philadelphia"],
            ["Dallas, GA", "US", "neutral"], ["Atlanta, TX", "US", "neutral"],
            ["Toronto", "US", "neutral"], ["Toronto, OH", "CA", "neutral"],
            ["Philadelphia", "CA", "neutral"], ["Arlington", "US", "neutral"]
        ]) {
            for (const page of [3, 4]) {
                compare(Scenes.resolve(game, {city, country}, page, false), scene, city)
                compare(Scenes.resolve(game, {city, country}, page, true), scene, city)
            }
        }
    }

    function test_batchThreeStations() {
        const game = {id: "1", league: "NHL", venue: "TD Garden"}
        for (const [city, country, scene] of [
            ["Montréal", "CA", "montreal"], ["Montreal, QC", "", "montreal"],
            ["Montréal, Québec", "CAN", "montreal"], ["Detroit, MI", "US", "detroit"],
            ["Seattle", "USA", "seattle"], ["Minneapolis", "US", "minneapolis"],
            ["Minneapolis–St. Paul", "US", "minneapolis"], ["Twin Cities", "US", "minneapolis"],
            ["St. Paul, MN", "", "minneapolis"], ["Saint Paul, Minnesota", "USA", "minneapolis"],
            ["St. Paul", "US", "neutral"], ["St. Paul, OR", "US", "neutral"],
            ["Montreal", "US", "neutral"], ["Montréal, ON", "CA", "neutral"],
            ["Detroit, OR", "US", "neutral"], ["Seattle, WA", "CA", "neutral"],
            ["Minneapolis, KS", "US", "neutral"]
        ]) {
            for (const page of [3, 4]) {
                compare(Scenes.resolve(game, {city, country}, page, false), scene, city)
                compare(Scenes.resolve(game, {city, country}, page, true), scene, city)
            }
        }
    }

    function test_batchFourStations() {
        const game = {id: "1", league: "NHL", venue: "TD Garden"}
        for (const [city, country, scene] of [
            ["San Diego", "US", "san-diego"], ["San Diego, California", "", "san-diego"],
            ["Denver", "", "denver"], ["Denver, CO", "USA", "denver"],
            ["Pittsburgh", "US", "pittsburgh"], ["Pittsburgh, PA", "", "pittsburgh"],
            ["San Diego, TX", "US", "neutral"], ["Denver, PA", "US", "neutral"],
            ["Pittsburgh", "CA", "neutral"], ["Pittsburg, CA", "US", "neutral"],
            ["Commerce City, CO", "US", "neutral"], ["SD", "US", "neutral"]
        ]) {
            for (const page of [3, 4]) {
                compare(Scenes.resolve(game, {city, country}, page, false), scene, city)
                compare(Scenes.resolve(game, {city, country}, page, true), scene, city)
            }
        }
    }

    function test_batchFiveStations() {
        const game = {id: "1", league: "NHL", venue: "Nationwide Arena"}
        for (const [city, country, scene] of [
            ["Columbus", "US", "columbus"], ["Cleveland", "US", "cleveland"], ["Dublin", "IE", "dublin"],
            ["Columbus, OH", "", "columbus"], ["Cleveland, Ohio", "U.S.A.", "cleveland"],
            ["Dublin, Ireland", "", "dublin"], ["Dublin", "IRL", "dublin"],
            ["Baile Átha Cliath", "Republic of Ireland", "dublin"],
            ["Columbus", "", "neutral"], ["Columbus, GA", "US", "neutral"],
            ["Cleveland, TN", "USA", "neutral"], ["Cleveland, OH", "CA", "neutral"],
            ["Dublin", "", "neutral"], ["Dublin", "US", "neutral"], ["Dublin, Ohio", "IE", "neutral"]
        ]) {
            for (const page of [3, 4]) {
                compare(Scenes.resolve(game, {city, country}, page, false), scene, city)
                compare(Scenes.resolve(game, {city, country}, page, true), scene, city)
            }
        }
    }

    function test_cincinnati() {
        for (const page of [3, 4])
            compare(Scenes.resolve(null, {city:"Cincinnati", country:"US"}, page, false), "cincinnati")
        const game = {id:"mlb:1", league:"MLB", venue:"Great American Ball Park"}
        compare(Scenes.resolve(game, {}, 0, false), "cincinnati")
        game.neutralSite = true
        compare(Scenes.resolve(game, {}, 0, false), "baseball")
    }
    function test_washington() {
        for (const page of [3, 4]) {
            for (const city of ["Washington, DC", "Washington, D.C.", "Washington, District of Columbia"])
                compare(Scenes.resolve(null, {city, country: "US"}, page, false), "washington")
            for (const city of ["Washington", "Washington, PA", "Washington State"])
                compare(Scenes.resolve(null, {city, country: "US"}, page, false), "neutral")
        }
        const game = {id:"mlb:1", league:"MLB", venueProvider:"mlb-stats", venueId:"3309"}
        compare(Scenes.resolve(game, {}, 0, false), "washington")
        game.venue = "Fenway Park"
        compare(Scenes.resolve(game, {}, 0, false), "baseball")
        game.venue = "Nationals Park"
        game.neutralSite = true
        compare(Scenes.resolve(game, {}, 0, false), "baseball")
    }

    function test_customStationSkylines() {
        const game = {id: "1", league: "NHL", venue: "TD Garden"}
        for (const [city, scene] of [
            ["Milwaukee, WI", "milwaukee"], ["Milwaukee, OR", "neutral"],
            ["St. Louis, MO", "st-louis"], ["Saint Louis, Missouri", "st-louis"], ["St. Louis, MI", "neutral"],
            ["Buffalo, NY", "buffalo"], ["Buffalo, Wyoming", "neutral"],
            ["Indianapolis, IN", "indianapolis"], ["Indianapolis, IA", "neutral"],
            ["Nashville, TN", "nashville"], ["Nashville, IN", "neutral"],
            ["Las Vegas, Nevada", "las-vegas"], ["Las Vegas, NM", "neutral"], ["Paradise", "neutral"],
            ["Baltimore, MD", "baltimore"], ["Baltimore, Ohio", "neutral"],
            ["Charlotte, North Carolina", "charlotte"], ["Charlotte, MI", "neutral"],
            ["Kansas City, KS", "kansas-city"], ["Kansas City, MO", "kansas-city"],
            ["San Francisco Bay Area", "san-francisco"], ["Miami, FL", "miami"],
            ["Houston, Texas", "houston"], ["Phoenix, Arizona", "phoenix"],
            ["Tampa Bay", "tampa"], ["Salt Lake City, UT", "salt-lake-city"],
            ["Miami, Oklahoma", "neutral"], ["Houston, PA", "neutral"],
            ["Phoenix, OR", "neutral"], ["Glendale", "neutral"], ["Sandy", "neutral"]
        ]) {
            const station = {city, country: "US"}
            compare(Scenes.resolve(game, station, 0, false), "boston")
            compare(Scenes.resolve(game, station, 0, true), scene, city)
            for (const page of [3, 4])
                compare(Scenes.resolve(game, station, page, false), scene, city)
            compare(Scenes.resolve(game, {city, country: "Canada"}, 3, false), "neutral")
        }
    }

    function test_moreStationMarkets() {
        for (const [city, country, scene] of [
            ["Long Island, NY", "US", "manhattan"], ["Long Island, ME", "US", "neutral"],
            ["San José, CA", "US", "san-francisco"], ["San José", "CR", "neutral"],
            ["Anaheim", "US", "los-angeles"], ["Anaheim, CA", "CA", "neutral"],
            ["New Orleans", "US", "new-orleans"], ["Jacksonville", "US", "jacksonville"],
            ["Sacramento", "US", "sacramento"], ["West Sacramento, CA", "", "sacramento"],
            ["Calgary", "CA", "calgary"], ["Edmonton, Alberta", "CAN", "edmonton"],
            ["Vancouver", "CA", "vancouver"], ["Vancouver, B.C.", "", "vancouver"],
            ["Ottawa", "Canada", "ottawa"], ["Winnipeg, MB", "CA", "winnipeg"],
            ["Memphis", "US", "memphis"], ["San Antonio", "US", "san-antonio"],
            ["Orlando", "US", "orlando"], ["Portland, OR", "US", "portland"],
            ["Oklahoma City", "US", "oklahoma-city"], ["Raleigh", "US", "raleigh"],
            ["Portland", "US", "neutral"], ["Portland, USA", "", "neutral"],
            ["Portland, ME", "US", "neutral"], ["Vancouver", "US", "neutral"],
            ["Vancouver, WA", "CA", "neutral"], ["Ottawa, IL", "US", "neutral"],
            ["Jacksonville, NC", "US", "neutral"], ["Memphis, TX", "US", "neutral"],
            ["Raleigh, MS", "US", "neutral"], ["Edmonton, KY", "US", "neutral"]
        ]) {
            const station = {city, country}
            for (const page of [3, 4])
                compare(Scenes.resolve(null, station, page, false), scene, city)
            compare(Scenes.resolve({league: "NHL", venue: "TD Garden"}, station, 0, true), scene, city)
        }
    }

    function test_mlbVenueIds() {
        for (const [id, name, city, state, scene] of [
            ["1", "Angel Stadium", "Anaheim", "CA", "los-angeles"],
            ["2529", "Sutter Health Park", "Sacramento", "CA", "sacramento"],
            ["2529", "Sutter Health Park", "West Sacramento", "CA", "sacramento"],
            ["2", "Oriole Park at Camden Yards", "Baltimore", "MD", "baltimore"],
            ["7", "Kauffman Stadium", "Kansas City", "MO", "kansas-city"],
            ["32", "American Family Field", "Milwaukee", "WI", "milwaukee"],
            ["2889", "Busch Stadium", "St. Louis", "MO", "st-louis"],
            ["2395", "Oracle Park", "San Francisco", "CA", "san-francisco"],
            ["4169", "loanDepot park", "Miami", "FL", "miami"],
            ["2392", "Daikin Park", "Houston", "TX", "houston"],
            ["15", "Chase Field", "Phoenix", "AZ", "phoenix"],
            ["12", "Tropicana Field", "St. Petersburg", "FL", "tampa"]
        ]) {
            const game = {league: "MLB", id: "mlb:" + id, venueProvider: "mlb-stats", venueId: id}
            compare(Scenes.resolve(game, boston, 0, false), scene)
            Object.assign(game, {venue: name, venueCity: city, venueState: state})
            compare(Scenes.resolve(game, boston, 0, false), scene)
            game.venueState = "OR"
            compare(Scenes.resolve(game, boston, 0, false), "baseball")
            compare(Scenes.resolve({league: "MLB", venueId: id, venueProvider: "espn"}, boston, 0, false), "baseball")
            compare(Scenes.resolve({league: "MLB", venueId: id, venueProvider: "mlb-stats",
                                   venue: "Fenway Park"}, boston, 0, false), "baseball")
        }
    }

    function test_gameMarkets_data() {
        return [
            ["NBA", "Smoothie King Center", "new-orleans"],
            ["NFL", "Caesars Superdome · New Orleans, LA", "new-orleans"],
            ["NFL", "EverBank Stadium", "jacksonville"],
            ["NFL", "EverBank Stadium, Jacksonville, NC", "football"],
            ["NBA", "Golden 1 Center", "sacramento"],
            ["MLB", "Sutter Health Park · West Sacramento, CA", "sacramento"],
            ["NHL", "Scotiabank Saddledome, Calgary, AB", "calgary"],
            ["NHL", "Rogers Arena · Vancouver, British Columbia", "vancouver"],
            ["NHL", "Rogers Arena · Vancouver, WA", "arena"],
            ["NHL", "Canadian Tire Centre, Kanata, ON", "ottawa"],
            ["NHL", "Canadian Tire Centre, Ottawa, Ontario", "ottawa"],
            ["NHL", "Canadian Tire Centre, Ottawa, IL", "arena"],
            ["NBA", "FedExForum", "memphis"],
            ["NHL", "Canada Life Centre · Winnipeg, Manitoba", "winnipeg"],
            ["NHL", "Rogers Place · Edmonton, Alberta", "edmonton"],
            ["NHL", "Rogers Place · Vancouver, BC", "arena"],
            ["NBA", "Frost Bank Center", "san-antonio"],
            ["NBA", "Kia Center", "orlando"],
            ["NBA", "Moda Center", "portland"],
            ["NBA", "Moda Center, Portland, ME", "basketball"],
            ["NBA", "Paycom Center", "oklahoma-city"],
            ["NHL", "Lenovo Center", "raleigh"],
            ["NHL", "Honda Center · Anaheim, CA", "los-angeles"],
            ["MLB", "Miller Park", "milwaukee"],
            ["NBA", "Fiserv Forum, Milwaukee, WI", "milwaukee"],
            ["NHL", "Enterprise Center · Saint Louis, Missouri", "st-louis"],
            ["USA.1", "Energizer Park", "st-louis"],
            ["NHL", "KeyBank Center", "buffalo"],
            ["NFL", "Highmark Stadium, Orchard Park, NY", "buffalo"],
            ["NFL", "Highmark Stadium, Pittsburgh, PA", "football"],
            ["NBA", "Gainbridge Fieldhouse", "indianapolis"],
            ["NFL", "Lucas Oil Stadium, Indianapolis, IN", "indianapolis"],
            ["NHL", "Bridgestone Arena", "nashville"],
            ["NFL", "Nissan Stadium, Nashville, TN", "nashville"],
            ["USA.1", "GEODIS Park", "nashville"],
            ["NHL", "T-Mobile Arena · Las Vegas, NV", "las-vegas"],
            ["NFL", "Allegiant Stadium, Paradise, Nevada", "las-vegas"],
            ["NFL", "Allegiant Stadium, Las Vegas, NM", "football"],
            ["NHL", "T-Mobile Arena, Kansas City, MO", "arena"],
            ["MLB", "Oracle Park", "san-francisco"],
            ["NFL", "Levi’s Stadium, Santa Clara, CA", "san-francisco"],
            ["NBA", "Chase Center", "san-francisco"],
            ["NHL", "SAP Center at San José", "san-francisco"],
            ["USA.1", "PayPal Park, San Jose, CA", "san-francisco"],
            ["MENS-COLLEGE-BASKETBALL", "Haas Pavilion, Berkeley, CA", "san-francisco"],
            ["MENS-COLLEGE-BASKETBALL", "Maples Pavilion", "san-francisco"],
            ["MENS-COLLEGE-BASKETBALL", "Provident Credit Union Event Center", "san-francisco"],
            ["NFL", "Hard Rock Stadium, Miami Gardens, FL", "miami"],
            ["COLLEGE-FOOTBALL", "Hard Rock Stadium", "miami"],
            ["MLB", "loanDepot park", "miami"],
            ["NBA", "Kaseya Center", "miami"],
            ["NHL", "Amerant Bank Arena, Sunrise, FL", "miami"],
            ["NHL", "Amerant Bank Arena, Sunrise, AZ", "arena"],
            ["USA.1", "Nu Stadium at Miami Freedom Park", "miami"],
            ["USA.1", "Chase Stadium, Fort Lauderdale, FL", "miami"],
            ["NFL", "Reliant Stadium", "houston"],
            ["NFL", "NRG Stadium", "houston"],
            ["COLLEGE-FOOTBALL", "TDECU Stadium", "houston"],
            ["MENS-COLLEGE-BASKETBALL", "Fertitta Center", "houston"],
            ["MENS-COLLEGE-BASKETBALL", "Jon M. Huntsman Center", "salt-lake-city"],
            ["MENS-COLLEGE-BASKETBALL", "Pauley Pavilion", "los-angeles"],
            ["MENS-COLLEGE-BASKETBALL", "Pauley Pavilion presented by Wescom Financial", "los-angeles"],
            ["MLB", "Minute Maid Park", "houston"],
            ["NBA", "Toyota Center, Houston, TX", "houston"],
            ["USA.1", "Shell Energy Stadium · Houston, Texas", "houston"],
            ["NFL", "State Farm Stadium, Glendale, Arizona", "phoenix"],
            ["MLB", "Chase Field, Phoenix, AZ", "phoenix"],
            ["NBA", "Mortgage Matchup Center", "phoenix"],
            ["MENS-COLLEGE-BASKETBALL", "Desert Financial Arena", "phoenix"],
            ["NFL", "Raymond James Stadium", "tampa"],
            ["MLB", "Tropicana Field, St. Petersburg, FL", "tampa"],
            ["NHL", "Benchmark International Arena", "tampa"],
            ["NHL", "Amalie Arena", "tampa"],
            ["MENS-COLLEGE-BASKETBALL", "Yuengling Center", "tampa"],
            ["NFL", "M&T Bank Stadium, Baltimore, MD", "baltimore"],
            ["NFL", "Bank of America Stadium", "charlotte"],
            ["NBA", "Spectrum Center, Charlotte, NC", "charlotte"],
            ["USA.1", "Bank of America Stadium", "charlotte"],
            ["NFL", "GEHA Field at Arrowhead Stadium", "kansas-city"],
            ["NFL", "Arrowhead Stadium, Kansas City, KS", "football"],
            ["USA.1", "Children’s Mercy Park, Kansas City, KS", "kansas-city"],
            ["USA.1", "Sporting Park, Kansas City, MO", "soccer"],
            ["NBA", "Delta Center", "salt-lake-city"],
            ["NHL", "Delta Center, Salt Lake City, UT", "salt-lake-city"],
            ["COLLEGE-FOOTBALL", "Rice-Eccles Stadium", "salt-lake-city"],
            ["USA.1", "America First Field, Sandy, UT", "salt-lake-city"],
            ["NFL", "State Farm Stadium, Glendale, CA", "football"],
            ["NHL", "SAP Center, San Jose, Costa Rica", "arena"],
            ["NBA", "Toyota Center, Kennewick, WA", "basketball"],
            ["NBA", "Capital One Arena · Washington, D.C.", "washington"],
            ["NHL", "Capital One Arena", "washington"],
            ["USA.1", "Audi Field", "washington"],
            ["NFL", "Northwest Stadium, Landover, MD", "washington"],
            ["NFL", "Northwest Stadium, Washington, DC", "football"],
            ["MLB", "Nationals Park, Washington, PA", "baseball"],
            ["NFL", "SoFi Stadium · Inglewood, CA", "los-angeles"],
            ["NFL", "So-Fi Stadium", "los-angeles"],
            ["NFL", "Gillette Stadium, Foxboro, Massachusetts", "boston"],
            ["NFL", "MetLife Stadium · East Rutherford, NJ", "manhattan"],
            ["NBA", "Barclays Center", "manhattan"],
            ["NBA", "Barclays Center, New York, NY", "manhattan"],
            ["NBA", "Barclays Center, Brooklyn, MI", "basketball"],
            ["NHL", "UBS Arena", "manhattan"],
            ["NHL", "UBS Arena, Elmont, NY", "manhattan"],
            ["NHL", "UBS Arena, Brooklyn, NY", "arena"],
            ["NHL", "Prudential Center", "manhattan"],
            ["NHL", "Prudential Center, Newark, DE", "arena"],
            ["USA.1", "Sports Illustrated Stadium", "manhattan"],
            ["USA.1", "Red Bull Arena, Harrison, NJ", "manhattan"],
            ["USA.1", "Sports Illustrated Stadium, Harrison, NY", "soccer"],
            ["ENG.1", "Emirates Stadium, London, England", "london"],
            ["ENG.1", "Gtech Community Stadium, Brentford, England", "london"],
            ["ENG.1", "Gtech Community Stadium, London", "london"],
            ["ENG.1", "Gtech Community Stadium, Tottenham", "soccer"],
            ["ENG.1", "Tottenham Hotspur Stadium · Tottenham, London", "london"],
            ["ENG.1", "Wembley Stadium, Wembley, England", "london"],
            ["ENG.1", "Stamford Bridge", "london"],
            ["USA.1", "BMO Stadium", "los-angeles"],
            ["USA.1", "Dignity Health Sports Park · Carson, CA", "los-angeles"],
            ["MLB", "Citi Field, Flushing, NY", "manhattan"],
            ["MLB", "Wrigley Field", "chicago"],
            ["MLB", "Guaranteed Rate Field", "chicago"],
            ["MLB", "UNIQLO Field at Dodger Stadium", "los-angeles"],
            ["NBA", "Intuit Dome", "los-angeles"],
            ["NHL", "Crypto.com Arena", "los-angeles"],
            ["MLB", "Angel Stadium · Anaheim, CA", "los-angeles"],
            ["NHL", "Honda Center", "los-angeles"],
            ["NHL", "TD Garden", "boston"],
            ["COLLEGE-FOOTBALL", "Rose Bowl · Pasadena, CA", "los-angeles"],
            ["MENS-COLLEGE-BASKETBALL", "Madison Square Garden", "manhattan"],
            ["MLB", "Citi Field, Bronx, NY", "baseball"],
            ["NFL", "SoFi Stadium, Pasadena, CA", "football"],
            ["ENG.1", "Emirates Stadium · London, ON", "soccer"],
            ["NFL", "MetLife Stadium, New York, NY", "football"],
            ["NBA", "United Center Annex", "basketball"],
            ["NFL", "AT&T Stadium · Arlington, TX", "dallas"],
            ["NFL", "Cowboys Stadium", "dallas"],
            ["NHL", "American Airlines Center", "dallas"],
            ["NBA", "American Airlines Center, Dallas, Texas", "dallas"],
            ["USA.1", "Toyota Stadium · Frisco, Texas", "dallas"],
            ["COLLEGE-FOOTBALL", "Amon G. Carter Stadium, Fort Worth, TX", "dallas"],
            ["MENS-COLLEGE-BASKETBALL", "Schollmaier Arena", "dallas"],
            ["MLB", "Rogers Centre", "toronto"],
            ["MLB", "SkyDome", "toronto"],
            ["USA.1", "BMO Field · Toronto, Ontario, Canada", "toronto"],
            ["NHL", "Scotiabank Arena", "toronto"],
            ["NBA", "Air Canada Centre", "toronto"],
            ["NFL", "Mercedes-Benz Stadium", "atlanta"],
            ["USA.1", "Mercedes-Benz Stadium, Atlanta, GA", "atlanta"],
            ["NBA", "State Farm Arena", "atlanta"],
            ["MLB", "Truist Park", "atlanta"],
            ["MLB", "SunTrust Park · Atlanta, GA", "atlanta"],
            ["COLLEGE-FOOTBALL", "Bobby Dodd Stadium at Hyundai Field", "atlanta"],
            ["NFL", "Lincoln Financial Field", "philadelphia"],
            ["NBA", "Wells Fargo Center", "philadelphia"],
            ["NHL", "Xfinity Mobile Arena", "philadelphia"],
            ["MENS-COLLEGE-BASKETBALL", "Finneran Pavilion, Villanova, PA", "philadelphia"],
            ["NFL", "AT&T Stadium, Arlington, VA", "football"],
            ["NFL", "AT&T Stadium, Dallas, TX", "football"],
            ["NBA", "American Airlines Center, Fort Worth, TX", "basketball"],
            ["USA.1", "Toyota Stadium, Arlington, TX", "soccer"],
            ["USA.1", "Subaru Park, Philadelphia, PA", "soccer"],
            ["USA.1", "BMO Stadium, Toronto, ON", "soccer"],
            ["USA.1", "BMO Field, Los Angeles, CA", "soccer"],
            ["MLB", "Truist Park, Atlanta, TX", "baseball"],
            ["NHL", "Centre Bell · Montréal, QC", "montreal"],
            ["NHL", "Bell Centre", "montreal"],
            ["NHL", "Molson Centre", "montreal"],
            ["USA.1", "Stade Saputo", "montreal"],
            ["USA.1", "Saputo Stadium · Montreal, Quebec, Canada", "montreal"],
            ["USA.1", "Stade Olympique, Montréal, QC", "montreal"],
            ["MLB", "Olympic Stadium", "baseball"],
            ["NHL", "Centre Bell, Montréal, ON", "arena"],
            ["NBA", "Little Caesars Arena", "detroit"],
            ["NHL", "Little Caesars Arena, Detroit, Michigan", "detroit"],
            ["NHL", "Joe Louis Arena", "detroit"],
            ["NFL", "Ford Field", "detroit"],
            ["MLB", "T-Mobile Park", "seattle"],
            ["MLB", "T\u2011Mobile Park · Seattle, WA", "seattle"],
            ["MLB", "Safeco Field", "seattle"],
            ["NHL", "Climate Pledge Arena", "seattle"],
            ["NBA", "KeyArena", "seattle"],
            ["USA.1", "Lumen Field · Seattle, WA", "seattle"],
            ["NFL", "CenturyLink Field", "seattle"],
            ["NFL", "Qwest Field", "seattle"],
            ["COLLEGE-FOOTBALL", "Alaska Airlines Field at Husky Stadium", "seattle"],
            ["COLLEGE-FOOTBALL", "Husky Stadium, Seattle, WA", "seattle"],
            ["COLLEGE-FOOTBALL", "Husky Stadium", "football"],
            ["MENS-COLLEGE-BASKETBALL", "Alaska Airlines Arena at Hec Edmundson Pavilion", "seattle"],
            ["MLB", "Target Field, Minneapolis, MN", "minneapolis"],
            ["NBA", "Target Center", "minneapolis"],
            ["NFL", "U.S. Bank Stadium", "minneapolis"],
            ["NHL", "Grand Casino Arena, Saint Paul, MN", "minneapolis"],
            ["NHL", "Xcel Energy Center · St. Paul", "minneapolis"],
            ["USA.1", "Allianz Field", "minneapolis"],
            ["COLLEGE-FOOTBALL", "Huntington Bank Stadium", "minneapolis"],
            ["COLLEGE-FOOTBALL", "TCF Bank Stadium", "minneapolis"],
            ["MENS-COLLEGE-BASKETBALL", "Williams Arena", "minneapolis"],
            ["MENS-COLLEGE-BASKETBALL", "The Barn by Blue Cross and Blue Shield of Minnesota", "minneapolis"],
            ["MENS-COLLEGE-BASKETBALL", "The Barn", "basketball"],
            ["USA.1", "Allianz Field, Minneapolis, MN", "soccer"],
            ["NBA", "Target Center, St. Paul, MN", "basketball"],
            ["NFL", "Lumen Field, Detroit, MI", "football"],
            ["MLB", "Petco Park", "san-diego"],
            ["USA.1", "Snapdragon Stadium", "san-diego"],
            ["COLLEGE-FOOTBALL", "Snapdragon Stadium · San Diego, CA", "san-diego"],
            ["NFL", "Qualcomm Stadium", "san-diego"],
            ["MENS-COLLEGE-BASKETBALL", "Viejas Arena at Aztec Bowl", "san-diego"],
            ["MENS-COLLEGE-BASKETBALL", "LionTree Arena, La Jolla, CA", "san-diego"],
            ["MENS-COLLEGE-BASKETBALL", "RIMAC Arena, San Diego, CA", "san-diego"],
            ["MLB", "Coors Field", "denver"],
            ["NBA", "Ball Arena", "denver"],
            ["NHL", "Pepsi Center", "denver"],
            ["NFL", "Empower Field at Mile High", "denver"],
            ["USA.1", "DICK'S Sporting Goods Park", "denver"],
            ["USA.1", "Dick’s Sporting Goods Park · Commerce City, CO", "denver"],
            ["COLLEGE-FOOTBALL", "Folsom Field, Boulder, Colorado", "denver"],
            ["MENS-COLLEGE-BASKETBALL", "CU Events Center", "denver"],
            ["MLB", "PNC Park", "pittsburgh"],
            ["NFL", "Acrisure Stadium", "pittsburgh"],
            ["COLLEGE-FOOTBALL", "Heinz Field", "pittsburgh"],
            ["NHL", "PPG Paints Arena", "pittsburgh"],
            ["NHL", "CONSOL Energy Center", "pittsburgh"],
            ["MENS-COLLEGE-BASKETBALL", "Petersen Events Center", "pittsburgh"],
            ["MLB", "Petco Park, San Diego, TX", "baseball"],
            ["USA.1", "Dick’s Sporting Goods Park, Denver, CO", "soccer"],
            ["NHL", "Ball Arena, Boulder, CO", "arena"],
            ["MLB", "PNC Park, Philadelphia, PA", "baseball"],
            ["NHL", "PNC Arena", "raleigh"],
            ["NHL", "Nationwide Arena · Columbus", "columbus"],
            ["USA.1", "ScottsMiracle-Gro Field", "columbus"],
            ["USA.1", "Lower.com Field", "columbus"],
            ["USA.1", "Historic Crew Stadium", "columbus"],
            ["COLLEGE-FOOTBALL", "Ohio Stadium", "columbus"],
            ["MENS-COLLEGE-BASKETBALL", "Value City Arena at the Schottenstein Center", "columbus"],
            ["MLB", "Jacobs Field", "cleveland"],
            ["NBA", "Rocket Arena", "cleveland"],
            ["NBA", "Rocket Mortgage FieldHouse", "cleveland"],
            ["NFL", "Huntington Bank Field", "cleveland"],
            ["NFL", "FirstEnergy Stadium, Cleveland, OH", "cleveland"],
            ["MENS-COLLEGE-BASKETBALL", "Wolstein Center", "cleveland"],
            ["NFL", "Croke Park", "dublin"],
            ["COLLEGE-FOOTBALL", "Aviva Stadium · Dublin, Ireland", "dublin"],
            ["NHL", "Nationwide Arena, Columbus, GA", "arena"],
            ["MLB", "Progressive Field, Cleveland, TN", "baseball"],
            ["NFL", "FirstEnergy Stadium", "football"],
            ["NFL", "Municipal Stadium", "football"],
            ["NFL", "Croke Park, Dublin, OH", "football"],
            ["COLLEGE-FOOTBALL", "Aviva Stadium, Dublin, California", "football"]
        ].map(row => ({tag: row[0] + " " + row[1], league: row[0], venue: row[1], expected: row[2]}))
    }

    function test_gameMarkets(data) {
        const game = {id: "1", league: data.league, venue: data.venue}
        compare(Scenes.resolve(game, boston, 0, false), data.expected)
        compare(Scenes.resolve(game, chicago, 0, false), data.expected)
        game.neutralSite = true
        compare(Scenes.resolve(game, chicago, 0, false), Scenes.sportFor(game.league))
    }

    function test_metroAddresses() {
        for (const [venueCity, venueState, scene] of [["Sunrise","FL","miami"], ["Brooklyn","NY","manhattan"],
                ["Jacksonville","FL","jacksonville"], ["Portland","OR","portland"], ["Memphis","TN","memphis"],
                ["Raleigh","NC","raleigh"],
                ["Orchard Park","NY","buffalo"], ["Paradise","NV","las-vegas"], ["Las Vegas","NV","las-vegas"],
                ["Buffalo","NY","buffalo"], ["Nashville","TN","nashville"], ["St. Louis","MO","st-louis"],
                ["Newark","NJ","manhattan"], ["Elmont","NY","manhattan"], ["Harrison","NJ","manhattan"]]) {
            const game = {league: "NHL", venueCity, venueState, venueCountry: "US"}
            compare(Scenes.resolve(game, boston, 0, false), scene, venueCity)
            game.venueState = ""
            compare(Scenes.resolve(game, boston, 0, false), "arena", venueCity)
        }
    }

    function test_addressContext() {
        compare(Scenes.resolve({id: "2", league: "NFL", venueCity: "Pasadena", venueCountry: "US"},
                               boston, 0, false), "football")
        const game = {id: "1", league: "NFL", venueCity: "Inglewood", venueState: "CA", venueCountry: "USA"}
        compare(Scenes.resolve(game, boston, 0, false), "los-angeles")
        compare(Scenes.resolve({id: "1", league: "NFL"}, chicago, 0, false), "los-angeles")
        game.venue = "SoFi Stadium"
        game.venueState = "IL"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueState = "CA"
        game.venueCountry = "Canada"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCountry = "USA"
        game.venueCity = "Chicago"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCity = "Los Angeles, California"
        game.venue = "New stadium"
        compare(Scenes.resolve(game, boston, 0, false), "los-angeles")
        game.venueCity = "London"
        game.venueCountry = ""
        game.venueState = null
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCountry = "GB"
        compare(Scenes.resolve(game, boston, 0, false), "london")
        game.venue = "Gillette Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "football")
    }

    function test_batchTwoAddresses() {
        for (const [venueCity, venueState, venueCountry, scene] of [
            ["Arlington", "TX", "US", "dallas"], ["Arlington", "", "USA", "football"],
            ["Arlington, USA", "", "", "football"], ["Arlington, Texas, USA", "", "", "dallas"],
            ["Arlington", "VA", "USA", "football"], ["Dallas", "GA", "US", "football"],
            ["Frisco", "Colorado", "US", "football"], ["Atlanta", "Georgia", "USA", "atlanta"],
            ["Chester", "PA", "USA", "philadelphia"], ["Chester", "", "USA", "football"],
            ["Toronto", "ON", "CA", "toronto"], ["Toronto", "Ontario", "USA", "football"],
            ["Toronto", "OH", "CA", "football"]
        ]) {
            const game = {id: "nfl:1", league: "NFL", venueCity, venueState, venueCountry}
            compare(Scenes.resolve(game, boston, 0, false), scene, venueCity)
        }
    }

    function test_batchTwoProviders() {
        const mls = JSON.parse(localServer.fixture("globalcalendar/daily-mls"))
        const event = mls.events.find(e => e.competitions[0].venue.fullName === "Subaru Park")
        const soccer = Spoilers.matchup(Espn.parseGame(event, "usa.1"))
        compare(Scenes.resolve(soccer, chicago, 0, false), "philadelphia")
        const stats = JSON.parse(localServer.fixture("globalcalendar/daily-mlb"))
        for (const [id, scene] of [[2681, "philadelphia"], [5325, "dallas"]]) {
            const row = stats.dates[0].games.find(g => g.venue.id === id)
            const game = Spoilers.matchup(Stats.parseGame(row))
            compare(Scenes.resolve(game, chicago, 0, false), scene)
            game.venueCity = "Toronto"
            compare(Scenes.resolve(game, chicago, 0, false), "baseball")
        }
    }

    function test_batchThreeProviders() {
        const stats = JSON.parse(localServer.fixture("stats/scheduled")).dates[0].games[0]
        compare(Scenes.resolve(Spoilers.matchup(Stats.parseGame(stats)), chicago, 0, false), "detroit")
        const nfl = JSON.parse(localServer.fixture("espn/nfl-final")).events[0]
        compare(Scenes.resolve(Spoilers.matchup(Espn.parseGame(nfl, "nfl")), chicago, 0, false), "seattle")

        const event = JSON.parse(localServer.fixture("nhl/live")).games[0]
        for (const [name, city, scene] of [
            ["Centre Bell", "Montréal", "montreal"], ["Grand Casino Arena", "St. Paul", "minneapolis"],
            ["Xcel Energy Center", "Saint Paul", "minneapolis"], ["Grand Casino Arena", "Minneapolis", "arena"],
            ["Little Caesars Arena", "Seattle", "arena"]
        ]) {
            event.venue.default = name
            event.venueLocation = {default: city}
            compare(Scenes.resolve(Spoilers.matchup(Nhl.parseGame(event)), chicago, 0, false), scene)
        }
    }

    function test_batchThreeAddresses() {
        for (const [venueCity, venueState, venueCountry, scene] of [
            ["Montréal", "Québec", "CA", "montreal"], ["Montreal", "QC", "USA", "arena"],
            ["Detroit", "MI", "US", "detroit"], ["Seattle", "Washington", "US", "seattle"],
            ["St. Paul", "", "US", "arena"], ["Saint Paul", "MN", "USA", "minneapolis"],
            ["Minneapolis", "Kansas", "USA", "arena"]
        ]) {
            const game = {id: "1", league: "NHL", venueCity, venueState, venueCountry}
            compare(Scenes.resolve(game, boston, 0, false), scene, venueCity)
        }
    }

    function test_batchFourProviders() {
        const event = JSON.parse(localServer.fixture("espn/nba-live")).events[0]
        compare(Scenes.resolve(Spoilers.matchup(Espn.parseGame(event, "nba")), chicago, 0, false), "denver")
        const stats = JSON.parse(localServer.fixture("stats/scheduled")).dates[0].games[0]
        for (const [id, name, scene] of [[2680, "Petco Park", "san-diego"], [19, "Coors Field", "denver"],
                                         [31, "PNC Park", "pittsburgh"]]) {
            stats.venue = {id, name}
            const game = Spoilers.matchup(Stats.parseGame(stats))
            compare(Scenes.resolve(game, chicago, 0, false), scene)
            game.venue = ""
            compare(Scenes.resolve(game, chicago, 0, false), scene)
            game.venue = "Fenway Park"
            compare(Scenes.resolve(game, chicago, 0, false), "baseball")
            game.venue = name
            game.venueCity = "Boston"
            compare(Scenes.resolve(game, chicago, 0, false), "baseball")
        }
    }

    function test_batchFourAddresses() {
        for (const [venueCity, venueState, venueCountry, scene] of [
            ["San Diego", "CA", "US", "san-diego"], ["San Diego", "TX", "US", "soccer"],
            ["Denver", "Colorado", "USA", "denver"], ["Denver", "PA", "USA", "soccer"],
            ["Commerce City", "CO", "US", "denver"], ["Commerce City", "", "US", "soccer"],
            ["Boulder", "MT", "US", "soccer"], ["Pittsburgh", "Pennsylvania", "", "pittsburgh"],
            ["Pittsburgh", "PA", "Canada", "soccer"]
        ]) {
            const game = {id: "1", league: "USA.1", venueCity, venueState, venueCountry}
            compare(Scenes.resolve(game, boston, 0, false), scene, venueCity)
        }
    }

    function test_batchFiveAddresses() {
        for (const [venueCity, venueState, venueCountry, scene] of [
            ["Columbus", "OH", "US", "columbus"], ["Columbus", "GA", "US", "football"],
            ["Columbus", "", "USA", "football"], ["Cleveland, USA", "", "", "football"],
            ["Cleveland", "Ohio", "", "cleveland"], ["Cleveland", "TN", "USA", "football"],
            ["Dublin", "County Dublin", "IE", "dublin"], ["Dublin", "", "Ireland", "dublin"],
            ["Dublin", "OH", "US", "football"], ["Dublin", "OH", "IE", "football"],
            ["Dublin", "", "", "football"]
        ]) {
            const game = {id: "1", league: "NFL", venueCity, venueState, venueCountry}
            compare(Scenes.resolve(game, boston, 0, false), scene, venueCity)
        }
    }

    function test_batchFiveProviders() {
        const stats = JSON.parse(localServer.fixture("globalcalendar/daily-mlb"))
        const row = stats.dates[0].games.find(g => g.venue.id === 5)
        const game = Spoilers.matchup(Stats.parseGame(row))
        compare(Scenes.resolve(game, chicago, 0, false), "cleveland")
        game.venue = ""
        compare(Scenes.resolve(game, chicago, 0, false), "cleveland")
        game.venue = "PNC Park"
        compare(Scenes.resolve(game, chicago, 0, false), "baseball")

        const event = JSON.parse(localServer.fixture("espn/mls-live")).events[0]
        compare(Scenes.resolve(Espn.parseGame(event, "usa.1"), chicago, 0, false), "soccer")
        event.competitions[0].venue = {fullName: "ScottsMiracle-Gro Field", address: {city: "Columbus", state: "OH"}}
        compare(Scenes.resolve(Spoilers.matchup(Espn.parseGame(event, "usa.1")), chicago, 0, false), "columbus")
    }

    function test_aliasesAndConflicts() {
        const game = {id: "mlb:27", league: "mlb", b: "mlb:10"}
        for (const venue of ["Yankee Stadium · Bronx, NY", "YÁNKEE-STADIUM", "Yankee Stadium, New York, NY"])
            compare(Scenes.resolve(Object.assign({}, game, {venue}), boston, 0, false), "yankee")
        for (const venue of ["Yankee Stadium · Boston, MA", "Yankee Stadium Annex", "Stadium",
                            "Fenway Park, London", "Yankee Stadium, Fenway Park"])
            compare(Scenes.resolve(Object.assign({}, game, {venue}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {league: "usa.1", venue: "Yankee Stadium"}), boston, 0, false), "manhattan")
        compare(Scenes.resolve(Object.assign({}, game, {league: "mlb"}), boston, 0, false), "baseball")
    }

    function test_sharedArena() {
        const event = JSON.parse(localServer.fixture("nhl/live")).games[0]
        event.venue.default = "United Center · Chicago, IL"
        event.venueId = "fixture-ice"
        event.neutralSite = false
        const ice = Spoilers.matchup(Nhl.parseGame(event))
        compare(ice.venueProvider, "nhl")
        compare(ice.venueId, "fixture-ice")
        compare(ice.neutralSite, false)
        const nba = JSON.parse(localServer.fixture("espn/nba-final")).events[0]
        const court = Espn.parseGame(nba, "nba")
        for (const compact of [true, false]) {
            compare(Scenes.resolve(ice, boston, 0, compact), compact ? "boston" : "united-ice")
            compare(Scenes.resolve(court, boston, 0, compact), compact ? "boston" : "united-court")
        }
        compare(Scenes.resolve(ice, chicago, 1, false, "nhl"), "arena")
        compare(Scenes.resolve(court, chicago, 2, false, "nba"), "basketball")
        event.neutralSite = true
        compare(Scenes.resolve(Nhl.parseGame(event), chicago, 0, false), "arena")
        court.venue = "United Center, London"
        compare(Scenes.resolve(court, chicago, 0, false), "basketball")
        court.venue = "United Center"
        court.league = "mens-college-basketball"
        compare(Scenes.resolve(court, chicago, 0, false), "chicago")
        for (const city of ["Chicago", "Chicago, IL", "Chicago, Illinois"]) {
            compare(Scenes.resolve(ice, {city, country: "US"}, 4, false), "chicago")
            compare(Scenes.resolve(ice, {city, country: "CA"}, 3, false), "neutral")
        }
    }

    function test_providerIdentity() {
        const game = {id: "mlb:72", league: "MLB", venueProvider: "mlb-stats", venueId: 3313}
        compare(Scenes.resolve(game, boston, 0, false), "yankee")
        compare(Scenes.resolve(Object.assign({}, game, {venueId: "3"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Fenway Park"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Citi Field"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venueProvider: "espn"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venueProvider: "espn", venue: "Fenway Park"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {venueId: "unknown"}), boston, 0, false), "baseball")
    }

    function test_marketIds() {
        const game = {id: "mlb:72", league: "MLB", venueProvider: "mlb-stats"}
        for (const [venueId, scene] of [["4", "chicago"], ["17", "chicago"], ["22", "los-angeles"],
                                        ["5325", "dallas"], ["14", "toronto"], ["4705", "atlanta"],
                                        ["24", "montreal"], ["2394", "detroit"], ["680", "seattle"],
                                        ["3312", "minneapolis"], ["2681", "philadelphia"], ["3289", "manhattan"]]) {
            game.venueId = venueId
            compare(Scenes.resolve(game, boston, 0, false), scene)
        }
        game.venueCity = "Bronx"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venueCity = "Flushing"
        game.venue = "Yankee Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_batchThreeStatsIds() {
        const game = {id: "1", league: "MLB", venueProvider: "mlb-stats", venueId: 24, venue: "Olympic Stadium"}
        compare(Scenes.resolve(game, boston, 0, false), "montreal")
        game.venueId = 5209
        compare(Scenes.resolve(game, boston, 0, false), "detroit")
        game.venueCity = "Montréal, QC"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venueCity = ""
        game.venueId = 4879
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = "Target Field"
        game.venueId = 2394
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venueId = 3312
        compare(Scenes.resolve(game, boston, 0, false), "minneapolis")
        game.venueCity = "St. Paul"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_protectedMarket() {
        const event = JSON.parse(localServer.fixture("espn/epl-scheduled")).events[0]
        const venue = event.competitions[0].venue
        venue.address = {city: "London", country: "England"}
        const masked = Spoilers.matchup(Espn.parseGame(event, "eng.1"))
        compare(Scenes.resolve(masked, boston, 0, false), "london")
        venue.address.country = "Canada"
        compare(Scenes.resolve(Spoilers.matchup(Espn.parseGame(event, "eng.1")), boston, 0, false), "soccer")
    }

    function test_neutralRefresh() {
        const game = {id: "mlb:55", league: "mlb"}
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Fenway Park"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {neutralSite: true}), boston, 0, false), "baseball")
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Yankee Stadium"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {neutralSite: false}), boston, 0, false), "yankee")
        compare(Scenes.resolve(null, boston, 0, false), "boston")
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_feedToProtectedMatchup() {
        const stats = JSON.parse(localServer.fixture("upcoming/mlb-nyy-march-window"))
        const row = stats.dates.reduce((rows, day) => rows.concat(day.games), []).find(g => g.venue?.name === "Yankee Stadium")
        const game = Stats.parseGame(row)
        compare(game.venueProvider, "mlb-stats")
        compare(game.venueId, "3313")
        compare(Details.normalizeDetail(game).venueId, "3313")
        const masked = Spoilers.matchup(game)
        compare(masked.venueProvider, "mlb-stats")
        compare(masked.venueId, "3313")
        compare(Scenes.resolve(masked, boston, 0, false), "yankee")

        const event = JSON.parse(localServer.fixture("mlb/mlb-scheduled")).events[0]
        event.competitions[0].venue.id = "fixture-id"
        event.competitions[0].neutralSite = true
        const espn = Spoilers.matchup(Espn.parseGame(event, "mlb"))
        compare(espn.venueProvider, "espn")
        compare(espn.venueId, "fixture-id")
        compare(espn.neutralSite, true)
        compare(Scenes.resolve(espn, boston, 0, false), "baseball")
        event.competitions[0].neutralSite = false
        compare(Scenes.resolve(Espn.parseGame(event, "mlb"), boston, 0, false), "fenway")
    }
}
