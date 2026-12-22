# Game radio evidence

Reviewed December 21, 2026 against the [station catalog](../../audio/stations.json). These are published assignments. The schedule checks use no audio. A team page can establish which station was scheduled without establishing what the app’s stream carried.

## Player checks

The [760 × 560 picker](listen.png) shows a **fixture** with the Yankees at Boston. The two station choices and their regional notes come from the production UI. The playback test uses a local audio source. A separate protected-game test keeps the result hidden as a listing changes, a saved choice conflicts and the game ends.

## Dated NHL assignments

Dates are local to the arena. Each linked label comes from that team’s game preview. A blank side means this review has no game-specific evidence for it.

| 2026 game | Away radio | Home radio | Catalog interpretation |
| --- | --- | --- | --- |
| Nov 27 · Toronto at Boston | [TSN 1050](https://www.nhl.com/mapleleafs/news/leafs-bruins-nov-27-2026) | | Toronto maps to `tsn-1050`. Boston has season evidence below. |
| Dec 15 · Toronto at Minnesota | [TSN 1050](https://www.nhl.com/mapleleafs/news/game-day-wild-dec-15-2026) | [KFAN 100.3](https://www.nhl.com/wild/news/game-preview-maple-leafs-vs-wild-121526) | Both sides match, away `tsn-1050` and home `kfan`. |
| Dec 18 · Nashville at NY Rangers | | [ESPN 1050 AM](https://www.nhl.com/rangers/news/topic/pregame-notes/rangers-vs-predators-pregame-notes-12-18-26) | New York’s alternate is absent. Neither Toronto’s TSN 1050 nor New York’s 880 covers this assignment. |
| Dec 20 · NY Rangers at NY Islanders | [ESPN 880 AM](https://www.nhl.com/rangers/news/topic/pregame-notes/rangers-at-islanders-pregame-notes-12-20-26) | | The Rangers return to `espn-new-york`. |
| Dec 21 · Washington at Toronto | [106.7 The Fan, Capitals Radio Network](https://www.nhl.com/capitals/news/caps-head-north-to-face-leafs) | [SPORTSNET 590](https://www.nhl.com/mapleleafs/news/game-day-vs-capitals-dec-21-2026) | Toronto maps to `sportsnet-590`. Washington’s station is absent despite the shared “Fan” branding. |

The [Rangers schedule](https://www.nhl.com/rangers/team/broadcast) lists both 880 and 1050. An explicit alternate takes precedence over a usual station even when the catalog lacks that alternate. The Toronto examples also show why a single Maple Leafs default would be unreliable. These pages do not establish which labels the app’s score providers supplied.

## Standing rights and online limits

| Market | Published guidance |
| --- | --- |
| Boston | The [Bruins’ 2026–27 announcement](https://www.nhl.com/bruins/news/topic/game-day-coverage/nhl-announces-2026-27-national-television-broadcast-schedule-bruins-set-for-20-national-tv-appearances) names 98.5 The Sports Hub for the season. The [Patriots’ own simulcast](https://www.patriots.com/audio/game-broadcast-info) of that station allows US desktop access and limits mobile listening to the local market. That policy applies to the Patriots service. |
| Boston | [WEEI 93.7](https://www.audacy.com/weei/stations/weei/how-to-listen-to-red-sox-games) lists online Red Sox coverage in New England except Fairfield County, Connecticut. |
| New York | [WFAN](https://www.audacy.com/wfan/how-to-listen-to-yankees-games) lists Yankees coverage in New York, Connecticut, New Jersey and parts of Pennsylvania, with county exclusions near Philadelphia. |
| Chicago | [104.3 The Score](https://www.audacy.com/thescorechicago/sports/how-to-listen-to-cubs-games) lists Cubs coverage in Iowa, much of Illinois and parts of Indiana. Check the station’s county list for exclusions, including Morgan County, Illinois. |
| Toronto | The [Blue Jays](https://www.mlb.com/bluejays/schedule/watch) list CJCL 590 AM and caution that affiliates can miss games. [Sportsnet’s season announcement](https://www.sportsnet.ca/mlb/article/sportsnet-announces-coverage-plans-for-blue-jays-season/) identifies Sportsnet 590 The FAN. Neither source establishes online carriage through the catalog stream. |

The station guides describe their own services. To verify online play-by-play separately, record the game, side, local time, listening region, station and what was audible during live play. Distinguish game commentary, replacement programming, an explicit restriction and a connection failure. A successful connection alone leaves the game audio unverified.

## Reviewed NHL schedules

The [Blue Jackets](https://www.nhl.com/bluejackets/multimedia/broadcast-schedule) published 59 assignments from December through April. They listed WBNS-FM for 43 games and 93.3 The Bus for 16. For example, [December 21 at Philadelphia](https://www.nhl.com/bluejackets/news/game-preview-122126) uses WBNS. December 22 against Montréal moves to The Bus, which is absent from this catalog. The [Rangers](https://www.nhl.com/rangers/team/broadcast) published 14 December assignments, ten on ESPN 880 and four on ESPN 1050. The tables overlap on December 13, so there are 72 distinct games plus the three [Toronto previews](../../ui/NhlRadio.js).

The [offline converter](../../tools/nhl-radio.py) matches each club’s local date, Eastern time, opponent and side to the official season schedule. Its frequency mappings apply only within that club’s own radio column. Review the generated diff before replacing [the bundled schedule](../../ui/NhlRadioSchedule.js). Blank cells supply no assignments. The app makes no requests to team websites. Runtime checks require the NHL game ID, both teams and exact UTC start, and defer to typed game listings. A rescheduled game loses the old assignment. These snapshots need a fresh review when teams announce changes.

To reproduce with Python 3.11 or later, save the four responses under `build` and compare with the bundled results. The team sites roll forward during the season, so later runs may differ.

```sh
curl -fsS https://www.nhl.com/bluejackets/multimedia/broadcast-schedule -o build/11b-bluejackets.html
curl -fsS https://www.nhl.com/rangers/team/broadcast -o build/11b-rangers.html
for club in CBJ NYR; do
    curl -fsS "https://api-web.nhle.com/v1/club-schedule-season/$club/20262027" -o "build/11b-$club.json"
done
python3 tools/nhl-radio.py build > build/11b-generated.js && diff -u ui/NhlRadioSchedule.js build/11b-generated.js
```

## MLB schedule checks

The opt-in [field check](../../scores/tests/check-mlb-radio.mjs) reads one schedule day from standard input and runs the same parser, matching code and station catalog as the app. It counts each home or away side once if at least one listed station matches. National radio does not count for either side. These samples measure catalog overlap, not accuracy across the season.

| MLB schedule | Games | Matched sides | Examples |
| --- | ---: | ---: | --- |
| [June 12, 2026](https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2026-06-12&hydrate=team,linescore,broadcasts) | 15 | 11 / 30 | Texas at Boston matched KRLD-FM and WEEI. |
| [June 19, 2026](https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2026-06-19&hydrate=team,linescore,broadcasts) | 14 | 10 / 28 | Toronto at Chicago matched SN590 and WSCR. Seattle and the Dodgers now match KIRO 710AM and KLAC AM570, up from 8 sides overall. |
| [November 1, 2025](https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2025-11-01&hydrate=team,linescore,broadcasts) | 1 | 2 / 2 | Dodgers at Toronto matched KLAC and SN590. Both clubs listed national ESPN Radio. Neither listing implies ESPN New York. |

Run from the repository root with Node and curl. The ordinary test suite uses local fixtures.

```sh
for day in 2026-06-12 2026-06-19 2025-11-01; do
    curl -fsS --max-time 20 "https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=$day&hydrate=team,linescore,broadcasts" |
        node scores/tests/check-mlb-radio.mjs || exit 1
done
```

## In-game checks on December 21, 2026

These checks used the app’s catalog, HTTP client, stream reader and Go decoder on the Linux test connection. No account, location override, speaker or recording was involved. A temporary local speech recognizer checked short samples in memory for team and play terms. This establishes evidence for a specific time and connection. It does not measure receiver sound, establish the listener’s geographic market or guarantee future carriage. No recognizer or model ships with the app.

### Columbus at Philadelphia · WBNS-FM, away

The [club preview](https://www.nhl.com/bluejackets/news/game-preview-122126) and its radio schedule both list 97.1 The Fan. The app matched WBNS-FM as a team listing. Stream metadata lacked a program title. At 6:45 p.m. Eastern a 30-second sample identified the teams during pregame coverage. At 7:11 p.m. the [NHL game feed](https://api-web.nhle.com/v1/gamecenter/2026020587/landing) showed live play in the first period. A 72-second sample contained team references alongside offside, the zone, the blue line and a deflection. That combination strongly supports live hockey commentary. There was no sign of a restriction or replacement program in this sample. The Philadelphia side has no verified catalog feed.

### New York at Cleveland · ESPN New York 880, away

The [NBA game page](https://www.nba.com/game/0022600411/box-score) lists 880 ESPN New York. The app suggested the same station as the Knicks’ usual outlet. It had no typed game listing for that side. [Cleveland’s listed stations](https://www.nba.com/cavaliers/news/preview-nykcle-261221) were outside the catalog. With the [ESPN scoreboard](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?dates=20261221) showing the first quarter, the decoder delivered 65 seconds at 7:12 p.m. Eastern and 75 seconds at 7:13 p.m. Local recognition found only generic sports terms. **Carriage is inconclusive.** These samples cannot distinguish a break, alternate programming, limited speech recognition or a regional restriction. Keep the unconfirmed label and manual choice.
