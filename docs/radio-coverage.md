# Game radio coverage

Reviewed December 2026. This is a guide to the stations already in the player. The matching rules live in [BroadcastStations.js](../ui/BroadcastStations.js). No station starts until you ask to listen.

## How the app chooses a station

A saved game choice wins. Otherwise, saved team choices come first, followed by game listings and then team stations. Within each group, your higher-ranked favorite comes first, then the home side. A station appears only once. The app checks the current player catalog before offering a stream.

- **Saved for this game** overrides the automatic list. **Saved for team** keeps your choice alongside any listed alternatives. A warning flags a different published station. Update a saved choice in **Details → Game radio settings**.
- **MLB listing** comes from the [league schedule](https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=2026-06-19&hydrate=team,linescore,broadcasts). Featuring an upcoming or live game or opening its details requests that day’s listings. Results expire after 15 minutes. A visible game can refresh them even when its score stays unchanged. The home team, away team and start time must identify exactly one game, including on doubleheader days.
- **Game listing** uses explicitly typed scoreboard radio entries. A **Team listing** uses a [reviewed NHL schedule or game preview](phase11b/evidence.md) where the scoreboard is silent. Home, away and national entries stay separate. All identifiable alternatives for each side are eligible. An explicit listing outside the catalog suppresses that side’s default.
- **Usual station · unconfirmed** means a documented team station. If two teams on the loaded slate share a flagship and play at the same time or start less than two hours apart, the app skips that fallback. A different identified station frees up the usual station. Ambiguous spellings keep it reserved. Disabled leagues and schedule changes can hide conflicts.
- **UK time slot · unconfirmed** is an inference from the [Premier League rights packages for 2025–29](https://www.premierleague.com/en/news/4165261). For a standalone kickoff, try talkSPORT on Saturday at 12.30 or Friday and Monday evenings, and BBC Radio 5 Live on Saturday at 17.30 or Sunday at 14.00 or 16.30, all UK times. Skip simultaneous fixtures, Saturday 15.00 and uncertain midweek slots. Packages identify a broadcaster, which may move a match to a secondary service.
- A station's web stream can carry different programming from its local signal. For example, the [Patriots' listening guide](https://www.patriots.com/news/how-to-watch-and-stream-monday-s-patriots-game-against-the-chiefs-nfl-week-15) describes geographic restrictions. The app shows [station-published guidance](phase11b/evidence.md) for Red Sox, Yankees and Cubs streams. It does not check your location or verify what is on air.

## Team stations and sources

| Station | Teams and references |
| --- | --- |
| WEEI 93.7 | [Red Sox](https://www.mlb.com/redsox/schedule/radio-affiliates) |
| 98.5 The Sports Hub | [Bruins, Celtics, Patriots](https://bbgi.com/beasley-media-group-celebrates-98-5-the-sports-hubs-15th-anniversary-in-boston/) and [Revolution](https://www.revolutionsoccer.net/news/matchday-guide-revs-vs-orlando-city-sc-september-19-2026) |
| WFAN | [Yankees](https://www.audacy.com/wfan/how-to-listen-to-yankees-games), [Giants](https://www.giants.com/podcasts/radio), [Brooklyn Nets](https://www.nba.com/nets/schedule) |
| ESPN New York 880 | [Knicks](https://www.nba.com/knicks/schedule), [New York Rangers](https://www.nhl.com/rangers/news/topic/features/rangers-at-islanders-pregame-notes-12-20-26) |
| 94WIP | [Phillies](https://www.audacy.com/94wip/how-to-listen-to-phillies-games), [Eagles](https://www.audacy.com/94wip/how-to-listen-to-philadelphia-eagles-games-on-the-radio) |
| 93.7 The Fan | [Pirates](https://www.mlb.com/amp/press-release/press-release-pirates-and-audacy-announce-extension-to-radio-broadcast-agreement.html), Pitt [football](https://pittsburghpanthers.com/sports/2018/3/7/game-broadcasts) and [men’s basketball](https://pittsburghpanthers.com/news/2026/12/20/mens-basketball-pitt-to-close-non-conference-slate-at-home-against-cleveland-state) |
| 97.1 The Ticket | [Tigers](https://www.audacy.com/971theticket/how-to-listen-to-tigers-games), [Lions](https://www.audacy.com/971theticket/how-to-listen-to-detroit-lions-games), [Red Wings](https://www.audacy.com/971theticket/how-to-listen-to-redwings-games), [Pistons](https://www.nba.com/pistons/schedule) |
| 104.3 The Score | [Cubs and Bulls](https://www.audacy.com/thescorechicago/sports/104-3-the-score-will-launch-on-fm-dial-on-feb-2) |
| 92.3 The Fan | [Browns](https://www.clevelandbrowns.com/audio/radio) |
| 97.1 The Fan | [Blue Jackets](https://www.nhl.com/bluejackets/multimedia/radio-network), Ohio State [football](https://ohiostatebuckeyes.com/sports/2022/4/11/az-guide) and [men’s basketball](https://ohiostatebuckeyes.com/documents/download/2026/11/6/2026-27_Ohio_State_Men_s_Basketball_Record_Book.pdf#page=1) |
| 92.9 The Game | [Hawks](https://www.audacy.com/929thegame/sports/atlanta-hawks/hawks-audacy-announce-long-term-partnership-extension), [Falcons and Atlanta United](https://www.atlutd.com/news/entercom-extends-broadcast-partnership-atlanta-united-and-atlanta-falcons) |
| 105.3 The Fan | [Cowboys](https://www.audacy.com/1053thefan/how-to-listen-to-dallas-cowboys-games), [Texas Rangers](https://www.audacy.com/1053thefan/how-to-listen-to-rangers-games), [Mavericks](https://www.nba.com/mavs/tunein) |
| KFAN 100.3 | [Vikings](https://www.vikings.com/audio/radio-network), [Wild](https://www.nhl.com/wild/news/minnesota-wild-iheartmedia-partnership-extension-101223) |
| Seattle Sports 710 | [Seahawks](https://sports.mynorthwest.com/nfl/seattle-seahawks/seattle-seahawks-radio-how-to-listen), [Mariners](https://www.mlb.com/mariners/schedule/broadcast-affiliates) |
| AM 570 LA Sports | [Dodgers](https://am570lasports.iheart.com/), [Clippers](https://www.nba.com/clippers/schedule) |
| 97.3 The Fan | [Padres](https://www.mlb.com/padres/press-release/padres-broadcast-schedule) |
| Sportsnet 590 The FAN | [Blue Jays](https://www.mlb.com/bluejays/schedule/watch) |
| TSN 690 | [Canadiens](https://www.nhl.com/canadiens/fans/broadcast) |

The [Raptors](https://www.nba.com/raptors/schedule) split games between networks. The [Timberwolves](https://www.nba.com/timberwolves/news/timberwolves-lynx-and-iheartmedia-minneapolis-announce-multidimensional-streaming-and-radio-partnership) have select games on KFAN. Both require game listings or a manual choice. A matching city alone does not qualify. For example, the [Bears' ESPN 1000](https://www.chicagobears.com/news/bears-announce-espn-1000-as-new-flagship-radio-station) is a different station from Chicago's The Score.

When updating this table, check the broadcaster, the team's canonical ID, the [station catalog](../audio/stations.json) and any alternate-station or rights changes. Add a fixture to [the matching tests](../scores/tests/tst_BroadcastStations.qml) for new rules.
