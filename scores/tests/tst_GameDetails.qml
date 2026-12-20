import QtQuick
import QtTest
import "../model/GameDetailModel.js" as Details

TestCase {
    name: "GameDetails"

    function test_providerLinks() {
        const source = "https://www.espn.com/nba/game/_/gameId/123"
        const preview = "https://espn.com/preview?id=123"
        compare(Details.providerLinks({link: source, links: [
            {key: "preview", label: "Untrusted", url: preview},
            {key: "preview", url: source}, {key: "highlights", url: source},
            {key: "constructor", url: preview}
        ]}), [{key: "source", label: "ESPN game", url: source},
            {key: "preview", label: "Preview", url: preview}])
        for (const host of ["nhl.com", "www.mlb.com", "www.espn.com"]) {
            const url = "https://" + host + "/game/1"
            compare(Details.providerUrl(url), url)
        }
        for (const url of ["file:///tmp/1", "http://espn.com/game", "https://espn.com@invalid.test/",
            "https://nhl.com.invalid.test/", "https://www.mlb.com:8080/", "https://espn.com/a b",
            "https://espn.com/a\nb", "https://espn.com/\\bad", "https://espn.com/" + "a".repeat(2048)]) {
            compare(Details.providerLinks({link: url, links: [{key: "preview", url}]}), [])
            compare(Details.normalizeSource({url}, null).url, null)
        }
    }
}
