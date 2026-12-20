# Skyline batch 5 · December 20, 2026

[All 19 markets](station-skylines.jpg) · [Radio](batch5-radio.jpg) · [Following](batch5-games.jpg) · [Compact](batch5-compact.jpg)

All 37 bundled stations now have a local skyline in Radio and Library. The comparison sheet shows one cropped Qt Radio header per market, in alphabetical order. The three batch sheets show Columbus, Cleveland and Dublin from left to right. Scores and games are synthetic, including the college football example in Dublin.

| Saved artwork | Station | Game used for review | Landmark framing |
| --- | --- | --- | --- |
| [Columbus](../../assets/scenes/columbus.png) | WBNS-FM · 97.1 The Fan | Red Wings at Blue Jackets | The first view put the Blue Jackets crest over LeVeque Tower. The second moves the crown to the far right, opposite the arch of the Main Street Bridge. |
| [Cleveland](../../assets/scenes/cleveland.png) | WKRK-FM · 92.3 The Fan | Reds at Guardians | The lit glass pyramid on the left and the taller downtown buildings on the right frame the score across [North Coast Harbor](https://www.thisiscleveland.com/media/press-resources/Why-Cleveland/urban-outdoors). |
| [Dublin](../../assets/scenes/dublin.png) | Off The Ball | Boston College vs. Notre Dame | The blue rings of the Convention Centre and the white cables of the [Samuel Beckett Bridge](https://www.visitdublin.com/guides/seven-dublin-bridges) frame the river. |

The built-in image generator used [Boston](../../assets/scenes/boston.png) as the sole style reference. All three selected PNGs are unmodified at 1402 × 1122. These are artistic interpretations. The [catalog](../../ui/SceneCatalog.js) uses the city tint and crops 22% of any vertical overflow from the top in full mode. Compact mode preserves the top edge.

## Location evidence

The [Qt market tests](../../tests/live_scores.cpp) now compare all station IDs in their rows against the [bundled directory](../../audio/stations.json). A new station needs a test case in both Radio and Library. For custom stations, use `Columbus, OH`, `Cleveland, OH` or `Dublin, Ireland` to disambiguate the city. The [resolver](../../ui/Scenes.js) also accepts Baile Átha Cliath. The [location tests](../../scores/tests/tst_Scenes.qml) cover missing and conflicting addresses, older venue names, moved games and neutral sites.

- **Columbus** includes [Nationwide Arena](https://www.nhl.com/bluejackets/news/blue-jackets-announce-2026-27-regular-season-nhl-schedule), the [Crew’s stadium](https://www.columbuscrew.com/stadium/), [Ohio Stadium](https://ohiostatebuckeyes.com/sports/2023/6/2/ohio-stadium) and the [Schottenstein Center](https://ohiostatebuckeyes.com/sports/2023/6/1/the-jerome-schottenstein-center).
- **Cleveland** includes [Progressive Field](https://statsapi.mlb.com/api/v1/venues/5?hydrate=location) with MLB venue ID 5, [Rocket Arena](https://www.nba.com/cavaliers/news/releases-rocket-arena-250218), [Huntington Bank Field](https://www.clevelandbrowns.com/news/browns-and-huntington-bank-create-partnership-with-vision-to-impact-northeast-ohio-community-and-beyond) and the [Wolstein Center](https://csuvikings.com/facilities/wolstein-center/1). The name FirstEnergy Stadium alone is ambiguous because [Reading uses it too](https://www.milb.com/reading/ballpark/guide).
- **Dublin** includes [Aviva Stadium](https://collegefootballireland.com/games/georgia-tech-vs-florida-state/) and [Croke Park](https://www.nfl.com/news/getting-to-croke-park-on-gameday). Dublin, Ohio does not select Irish artwork. Games marked neutral keep the sport fallback even when the venue is known.

## Linux review

Qt 6.12.1 passed all 18 test groups and all 9 groups available without the Go helper, D-Bus or LayerShell. Market, sport and location-change tests passed at 150% scaling. The original four demo captures matched pixel for pixel. The 30 new captures cover 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, including hidden scores and high contrast.

The [playback and recording test](../../tests/live_audio.cpp) kept two local streams connected through two passes across the 19 cities. The first pass waits for fades and exceeds the eight-entry glass cache. The second interrupts transitions and checks the visible glass samples against those from the first pass.

The three PNGs total 7,351,430 bytes. The unpackaged Linux executable grew from 123,235,032 to 130,591,448 bytes (+7.02 MiB). Across the same 17 market cases, median peak resident memory was 204.7 MiB before and 203.2 MiB after. Running all 20 cases reached 206.2 MiB. Chicago has two games for its different United Center layouts. Each median uses three fresh offscreen test processes without captures or an audio helper. Small differences can reflect run-to-run variation. The tests include Qt and the fixtures. Packaged size, extended sessions and native Windows and macOS rendering still need separate checks.

To regenerate the individual captures from a release build, run

```sh
mkdir -p build/batch5/final
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  SPORTS_TEST_CAPTURES="$PWD/build/batch5/final" SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  ./build/live_score_tests marketScenes:columbus marketScenes:cleveland marketScenes:dublin
```

Use `marketScenes` without a row name to capture the full directory. The comparison sheet uses a 1120 × 315 crop starting at (0, 61) in each 1120 × 896 Radio capture.

## Production prompts

Use the [outdoor brief v1](phase8-prompts.md#outdoor-brief-v1), one space and the corresponding location text. Only the second Columbus image ships with the app.

### Columbus · selected

Columbus, Ohio skyline across the Scioto River and the Scioto Mile, a beautiful setting at summer twilight. VITAL composition: on the FAR RIGHT place the beautifully lit golden Art Deco stepped pyramid crown and slender spire of LeVeque Tower, the hero landmark, at 91 percent across the image, almost touching the right edge but not cut off. Its gilded top starts 15 percent down from top edge. The other buildings to its left should be shorter, with a generous low gap at 75 percent across so the sky is quiet. Arrange the skyline in a line of historic and modern Columbus office buildings framing the middle but keep the center open. A single fine steel silver asymmetrical arch of Columbus's Main Street Bridge with vertical hangers on the LEFT, sweeping up at about 14 percent across, warm lit road deck receding diagonally to the center. The riverside trees and graceful steps of the Scioto Mile greenway a narrow line, rich green and gold with dotted amber promenade lights. HIGH horizon. Tops of buildings, arch and entire shoreline are all located in the upper THIRD of the photograph, waterline one third down from top. The entire lower TWO THIRDS are blue river with long radiant amber and rose-gold reflections, very quiet. Exquisite indigo and coral twilight sky, no visible sun, richly photographic. No adjoining tower next to LeVeque on the right. No sailboats, no Boston, no other bridges, no mountains, no text.

### Columbus · first candidate

Columbus, Ohio. Classic downtown Columbus skyline and Scioto Mile at blue hour viewed from low across the Scioto River by the west bank, in the same postcard series as the reference. On the LEFT the iconic Columbus Main Street Bridge, a single slender gently tilted steel arch, painted light silver and illuminated cool white, a clean asymmetrical curve spanning the left third with fine vertical hangers and a very low deck with warm lights. Behind it, mature trees lining the riverside. On the RIGHT the distinctive stepped ivory Art Deco crown and delicate spire of LeVeque Tower glowing in golden light with the dark rectangular Rhodes State Office Tower, and an authentic midwestern downtown silhouette. A low line of leafy riverside parkland and glowing promenade lamps. Soft open band of peach sky in the upper center and coral and lavender striated clouds. Camera very low near the water so ALL the important scenery is very HIGH in the picture as in the reference. Tops at 9 percent from the top edge, arch crest 18 percent, bridge deck and the whole waterfront by 33 percent from the top. Lower two thirds only deep blue calm gently rippled river with long luminous gold, white and rose colored reflections and subtle shadows. No Boston architecture, no boats, no hills, no stadium, no lettering, no duplicated arches or giant cable-stayed pylons.

### Cleveland

Cleveland, Ohio. An unforgettable Lake Erie summer twilight view from just offshore at North Coast Harbor toward the distinctive downtown Cleveland skyline. On the LEFT, close enough to recognize, the unmistakable Rock and Roll Hall of Fame building seen obliquely with a low broad luminous triangular sloping glass pyramid of fine gridded panes, a slim white tower and one white cantilevered drum above the pier. On the RIGHT cluster the iconic stepped pale-gold illuminated Art Deco pinnacle of Terminal Tower and the taller tiered and faceted crown and slim spire of Key Tower, with other downtown office buildings catching the last warm light. A narrow strip of warm amber harbor lights along the lakefront, a few delicate sailboat masts at far left. Quiet open space in the center of the peach and indigo sky, scattered streaks of coral clouds. Place the whole city HIGH in the image, like the reference, the main skyscrapers beginning 8 to 12 percent below the top edge and the shoreline at 33 percent from the top. The lower two thirds are uninterrupted rippling deep navy Lake Erie with long golden sunset and building reflections, very fine sharp detail of water. No bridge, no mountains, no Boston, no giant boats, no lettering, no instruments, no signage.

### Dublin

Dublin, Ireland, a luminous blue-hour photograph of the Docklands and River Liffey from a very low position above the water, facing east toward the Samuel Beckett Bridge. The unmistakable elegant modern WHITE harp-shaped Samuel Beckett Bridge is on the RIGHT, its one tall curved inclined white spine sweeps up over the right-hand third of the river with a precise fan of fine white cables like the strings of an Irish harp. Low slender horizontal road deck with warm lights. On the LEFT bank is the distinctive Convention Centre Dublin, a low boxy stone building pierced by a large leaning glass cylinder of softly lit stacked blue glass rings, flanked by a mix of low red brick quayside buildings and contemporary offices. Authentic Dublin scale: no skyscrapers. The low quays and bridge form one slim horizon band high up in frame. Crown of the sculptural pylon 9 percent down from top edge, buildings start 17 percent down, bridge deck 31 percent down, all buildings and shoreline within the TOP THIRD. Quiet open violet and apricot sunset sky in upper centre, coral streaked maritime clouds with tiny wisps of lilac. The entire lower TWO THIRDS show only softly rippling blue river water with long luminous streaks of warm amber, white and cool blue reflections. An Irish capital at dusk. One bridge only, no boats, no other pylons, no ferris wheels, no Boston architecture, no lettering or flags.
