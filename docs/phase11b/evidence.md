# Game radio evidence

Reviewed December 21, 2026 against the [station catalog](../../audio/stations.json). These are published assignments. No audio was played for this review. A team page can establish which station was scheduled without establishing what the app’s stream carried.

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

The other six rows in [the reviewed NHL assignments](../../ui/NhlRadio.js) come from the [Rangers broadcast schedule](https://www.nhl.com/rangers/team/broadcast). ESPN 880 AM is listed for December 15, 22 and 29, and ESPN 1050 AM for December 16, 27 and 31. Dates here use Eastern time. Match the [NHL scoreboard](https://api-web.nhle.com/v1/score/2026-12-21) game ID, both teams and UTC start exactly. A changed start or different game gets no credit from this table. This is a small set of reviewed games, with no recurring assumption about the next one.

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
