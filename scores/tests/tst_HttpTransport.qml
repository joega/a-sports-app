import QtQuick
import QtTest

TestCase {
    name: "ScoreTransport"
    readonly property double start: Date.parse("2026-11-25T03:10:00Z")

    function init() {
        failOnWarning(/.*/)
        localServer.reset()
    }

    function test_transport_data() {
        return [
            {tag: "stall", code: "timeout"},
            {tag: "trickle", code: "timeout"},
            {tag: "oversize", code: "invalid-data"},
            {tag: "chunked-limit", code: ""},
            {tag: "chunked", code: "invalid-data"},
            {tag: "redirect", code: "unavailable"},
            {tag: "limit", code: ""},
            {tag: "503", code: "server", pause: 60000},
            {tag: "http-date", mode: "503", code: "server",
             header: "Wed, 21 Oct 2015 07:28:00 GMT", pause: 0},
            {tag: "http-date-cap", mode: "503", code: "server",
             header: "Fri, 01 Jan 2100 00:00:00 GMT", pause: 86400000},
            {tag: "explicit-delay", mode: "503", code: "server", header: "91", pause: 91000},
            {tag: "429", code: "rate-limited", header: "9999999", pause: 86400000}
        ]
    }

    function test_transport(data) {
        const results = []
        localServer.enqueue(data.mode || data.tag, data.header || "")
        // Use the production deadline for 2 MiB transfers, independent of the 600 ms timeout probes.
        const bulk = ["limit", "chunked-limit", "chunked"].includes(data.tag)
        const http = bulk ? bulkHttp : localHttp
        http.request({url: "https://site.api.espn.com/scores?dates=20261124", startedAt: start},
            result => results.push(result))
        tryVerify(() => results.length > 0, bulk ? 12000 : 3000)
        compare(localServer.paths, ["/scores?dates=20261124"])
        const response = results[0]
        if (data.code) {
            compare(response.exitCode, 4)
            const error = JSON.parse(response.body)
            compare(error.code, data.code)
            compare(error.retryAfterMs, data.pause || 0)
            if (data.code === "timeout")
                verify(response.completedAt >= start + 590)
        } else {
            compare(response.exitCode, 0)
            compare(response.body.length, 2097152)
        }
        compare(results.length, 1)
    }

}
