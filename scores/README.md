# Score service

Adapted from Sportray commit `546a494a802d409fb440ce62bfc20f204291f639` under the [MIT license](Sportray-LICENSE.txt). The desktop score service, transport, gate, models, providers and offline tests are vendored here. The app needs no sibling project or Python runtime.

The session owns one `LiveScores` instance. Its `games` and `statusByLeague` projections use the same dated snapshots. The default date follows the local clock. An overnight live game keeps its league on the previous day until the game ends or another day passes. An explicit YYYYMMDD overrides that behavior. Returning to a recently viewed date can reuse an in-memory result. Failed and partial refreshes preserve the last complete result and its timestamp.

Scoreboards use NHL’s API for hockey and ESPN for MLB, NBA, NFL, NCAA football, NCAA men’s basketball, Premier League and MLS. NHL and MLB are enabled by default. The pinned 269-team catalog includes selected NCAA teams. A scoreboard can include teams outside that catalog. Per-period scores, NHL goals, NBA leaders, baseball counts, available statistics and optional odds come from the same daily responses.

MLB can also use the MLB StatsAPI. Three consecutive MLB failures move that provider into a 15-minute cooldown. A provider change preserves team IDs and matches games within the cached slate by a unique home team, away team and start time. An ambiguous or rescheduled game may receive a different ID. No team images are downloaded by this service.

[Standings](StandingsService.qml) and [team schedules](ScheduleService.qml) load on demand. Both college leagues lack a verified standings route. Team schedules cover the previous 14 days, today and the next 20 days in local time. The service reads NHL club months, an MLB StatsAPI team range or ESPN season phases. It labels incomplete schedules, including ESPN phases that cannot prove full coverage. Each team request plan is capped at eight sequential reads. Schedules retain up to 16 teams in memory and standings keep one table per supported league. Both show their last success time, mark stale data after 15 minutes and enforce a one-minute retry interval. The shared queue gives daily scores priority until a browse request has waited 20 seconds. Browsing never updates live score or alert baselines.

The production transport accepts only reviewed routes and rejects redirects. It limits responses to 2 MiB with a second conservative character limit in QML. Only the larger ESPN season and soccer fixture/result responses use the full character allowance. Offline tests can set `standingsFixtures` to a map of league IDs to raw JSON strings and `scheduleFixtures` to a map of team IDs to normalized games.

On Linux, the gate shares Sportray's host locks and monotonic cooldown records under `$XDG_RUNTIME_DIR/sportray-https`. An unsafe or missing runtime directory blocks requests. Elsewhere the gate uses application-local storage. The per-host three-second gap starts at completion. An HTTP 429 or 503 pause applies even to manual refreshes.

Following uses Sportray’s `desktop/FollowingGames.js` selector for team priority, watches and league order. The adapted `WatchPolicy.js` stores the expiry by canonical game ID. A watch lasts at most 30 days. A final or canceled game shortens that to six hours to accommodate corrections.

[GameIdentity.js](../ui/GameIdentity.js) matches saved MLB station choices and protections across restarts. In uncertain same-day doubleheaders it shields plausible matches and withholds the station override. Revealing one leaves its sibling protected. [SpoilerPresentation.js](model/SpoilerPresentation.js) adapts Sportray’s safe-field projection and limited session reveals. New result-bearing components should consume `session.radio.rows` and check `canAnnounce` at delivery time. Global reveals do not enable alerts.

Run `ctest --test-dir build -R '^(scores|provider_gate)$' --output-on-failure` from the project root. The Qt Quick tests use raw fixtures, controlled time and a loopback HTTP server. The Linux gate test runs the vendored Sportray Python pacing helper in a temporary runtime directory. No test contacts a sports provider.
