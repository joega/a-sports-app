# Score service

Adapted from Sportray commit `546a494a802d409fb440ce62bfc20f204291f639` under the [MIT license](Sportray-LICENSE.txt). The desktop score service, transport, gate, models, providers and offline tests are vendored here. The app needs no sibling project or Python runtime.

The session owns one `LiveScores` instance. Its `games` and `statusByLeague` projections use the same dated snapshots. The default date follows the local clock. An overnight live game keeps its league on the previous day until the game ends or another day passes. Selecting YYYYMMDD changes the visible date. With `keepLive` enabled, `liveGames` and `liveStatusByLeague` keep following the live slate for alerts, the ticker and radio pairing. The projections share one request per league at a time and origin pacing. Up to three detached views can subscribe to additional dates. A single-league window only requests that league on its extra date. Overlapping requests are coalesced. All active slots are protected from eviction within a cache of 16 slates plus up to one slot per selected league for each extra date. Returning to a recently viewed date can reuse an in-memory result. Failed and partial refreshes preserve the last complete result and its timestamp.

Scoreboards use NHL’s API for hockey and ESPN for MLB, NBA, NFL, NCAA football, NCAA men’s basketball, Premier League and MLS. NHL and MLB are enabled by default. The pinned 269-team catalog includes selected NCAA teams. A scoreboard can include teams outside that catalog. Per-period scores, NHL goals, NBA leaders, baseball counts, available statistics and optional odds come from the same daily responses.

MLB can also use the MLB StatsAPI. Three consecutive MLB failures move that provider into a 15-minute cooldown. A provider change preserves team IDs and matches games within the cached slate by a unique home team, away team and start time. An ambiguous or rescheduled game may receive a different ID. No team images are downloaded by this service.

[Standings](StandingsService.qml) and [schedules](ScheduleService.qml) load on demand. Both college leagues lack a verified standings route. Selecting a date reuses matching scoreboard data or requests one provider day per enabled, unprotected league. A provider day can omit games around local midnight, so it remains partial. Browsing never updates the live alert baseline.

The initial schedule spans the previous 14 days, today and the next 20 days, with 52 pages of 35 days on either side. Up to 32 favorites can share a combined view. Each team plan uses at most eight sequential reads. NHL coverage requires the neighboring provider days, MLB uses a validated range and ESPN season phases remain partial. [Cache policy](model/ScheduleCache.js) bounds the schedule cache to 64 team windows or league days. The owning profile saves normalized data in `schedule-cache.json` with an atomic 4 MiB limit. Reload revalidates teams, dates, IDs and coverage and skips data older than seven days. Midnight overlap is marked stale until refreshed.

Standings keep one table per supported league. Schedules and standings display their last success time, mark stale data after 15 minutes and enforce a one-minute retry interval. The shared queue gives daily scores priority until a browse request has waited 20 seconds. Details use [cached results](model/RecentForm.js) and only show form when five consecutive outcomes can be established. Game links are restricted to HTTPS pages on NHL, MLB and ESPN hosts.

### Radio assignments

Following and game details request extra listings for visible matchups, including a simultaneous game that shares a usual station. The app checks MLB's daily radio schedule and the [reviewed club pages](ClubRadio.h) through the existing browse queue. It does not send station preferences, alerts or recordings to the providers.

[RadioListings](RadioListings.qml) retains only parsed schedules in memory for 15 minutes. It drops expired entries, cancels unused work and waits at least a minute after failure. A response must agree on the ordered teams and exact start before it can supply a side. Blank and duplicate cells never create a confirmed assignment. A current club page takes precedence over the old bundled NHL schedule. The [matcher](../ui/BroadcastStations.js) preserves manual choices and distinguishes published, bundled and unconfirmed suggestions.

- The [NHL parser](providers/NhlRadioProvider.js) covers the Blue Jackets and Rangers from December 1, 2026 through April 10, 2027. The tables omit years, so verify the season header, dates, time zone rules, game ID prefix and club spellings before advancing the window.
- The [NFL parser](providers/GameRadioProvider.js) checks upcoming games for the Bears, Browns, Cowboys, Eagles, Giants, Patriots, Seahawks and Vikings. Cards need a dated kickoff and a matching event record. A club may remove these fields after kickoff.
- The [public club check](checks/tst_ClubRadio.qml) is opt-in. Run `QT_QPA_PLATFORM=offscreen ./build/scores/score_tests -input scores/checks/tst_ClubRadio.qml` during the season to check production requests and parsed counts. An empty schedule can indicate that no future game has a confirmed start. This check never starts a stream.

### Team recording

[TeamGameFeed](TeamGameFeed.qml) adds today and the next two local dates to the shared score queue for leagues with recording rules. The visible day and live alert baseline stay independent. Scheduled slates are rechecked at least every 15 minutes when the provider is available. A missing date, an incomplete result or an expired snapshot cannot by itself cancel a booking. The app honors provider flags for tentative times.

[TeamPlans](../ui/TeamPlans.js) matches official MLB game IDs across provider changes and resolves both sides to one UTC reservation. It uses the same station matcher as Listen. A UK time slot alone cannot identify a recording. The desktop [coordinator](../ui/TeamRecorder.qml) submits one change at a time against the current recorder revision. It rechecks failed submissions after a minute. The login recorder handles saved appointments without requesting sports data.

### Transport and testing

The production transport accepts only reviewed routes and rejects redirects. It limits responses to 2 MiB with a second conservative character limit in QML. Only the larger ESPN season and soccer fixture/result responses use the full character allowance. Offline tests can set `standingsFixtures` to a map of league IDs to raw JSON strings and `scheduleFixtures` to a map of team IDs to normalized games.

On Linux, the gate shares Sportray's host locks and monotonic cooldown records under `$XDG_RUNTIME_DIR/sportray-https`. An unsafe or missing runtime directory blocks requests. Elsewhere the gate uses application-local storage. The per-host three-second gap starts at completion. An HTTP 429 or 503 pause applies even to manual refreshes.

Following uses Sportray’s `desktop/FollowingGames.js` selector for team priority, watches and league order. The adapted `WatchPolicy.js` stores the expiry by canonical game ID. A watch lasts at most 30 days. A final or canceled game shortens that to six hours to accommodate corrections.

[GameIdentity.js](../ui/GameIdentity.js) matches saved MLB station choices and protections across restarts. In uncertain same-day doubleheaders it shields plausible matches and withholds the station override. Revealing one leaves its sibling protected. [SpoilerPresentation.js](model/SpoilerPresentation.js) adapts Sportray’s safe-field projection and limited session reveals. New result-bearing components should consume `session.radio.rows` and check `canAnnounce` at delivery time. Global reveals do not enable alerts.

Run `ctest --test-dir build -R '^(scores|provider_gate)$' --output-on-failure` from the project root. The Qt Quick tests use raw fixtures, controlled time and a loopback HTTP server. The Linux gate test runs the vendored Sportray Python pacing helper in a temporary runtime directory. These suites never contact a sports provider. The separate [public check](checks/tst_PublicProviders.qml) is opt-in and uses production transport and pacing. See the [test instructions](../README.md#test-playback-and-rendering).

[GameAlerts](../ui/GameAlerts.qml) observes Following on the current slate. The first fresh snapshot establishes a silent baseline, including after a stale interval, an app restart or a date change. A reminder requires crossing the lead time for a previously observed game. [TransitionDedupe](model/TransitionDedupe.js) retains up to 128 fingerprints for seven days, including events suppressed by the user’s policy. Fingerprints contain game identifiers, event types and, for score changes, both scores. The live profile stores them locally. If saving fails, delivery is suppressed. The window rechecks the spoiler policy, Following, freshness and quiet hours immediately before delivery.
