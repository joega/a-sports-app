# Skyline batch 4 · December 20, 2026

[Radio](batch4-radio.jpg) · [Following](batch4-games.jpg) · [Compact](batch4-compact.jpg)

Each sheet shows San Diego, Denver and Pittsburgh from left to right. These are actual Qt screens with sample scores. The five additional stations bring Radio and Library coverage to 34 of 37 across 16 markets.

| Saved artwork | Stations | Game used for review | Landmark framing |
| --- | --- | --- | --- |
| [San Diego](../../assets/scenes/san-diego.png) | KWFN-FM, KPBS | Dodgers at Padres | Twin towers on the left and palms on the right leave open sky behind the score. |
| [Denver](../../assets/scenes/denver.png) | KKFN-FM, KCFR | Lakers at Nuggets | Mountain peaks and the City Park pavilion sit left of the skyline. The ridge stays visible behind the compact scoreboard. |
| [Pittsburgh](../../assets/scenes/pittsburgh.png) | KDKA-FM | Ravens at Steelers | In the first view the player covered much of the bridge. The river-level view keeps the yellow arch on the left and the towers on the right. |

The built-in image generator used [Boston](../../assets/scenes/boston.png) as the sole style reference for each artistic interpretation. The three selected PNGs are unmodified at 1402 × 1122. The [scene catalog](../../ui/SceneCatalog.js) applies the existing city tint. Full mode trims 22% of any vertical overflow from the top. Compact mode keeps the top edge.

## Location evidence

Radio and Library follow the station. The [game resolver](../../ui/Scenes.js) checks the venue and address independently of the station. [Scene tests](../../scores/tests/tst_Scenes.qml) cover conflicting states, historical names, apostrophe variants and ambiguous abbreviations.

- **San Diego** includes [Snapdragon Stadium](https://www.sandiegofc.com/matchday/stadium/) and [UC San Diego’s LionTree Arena](https://ucsdtritons.com/facilities/rimac-arena/2). The arena accepts either La Jolla or San Diego in the feed.
- **Denver** includes [Ball Arena](https://www.nhl.com/news/colorado-s-pepsi-center-renamed-ball-arena-319500556) and [Empower Field at Mile High](https://www.denverbroncos.com/schedule/). Games in [Commerce City](https://www.coloradorapids.com/gameday/parkingandexitingthevenue) and [Boulder](https://cubuffs.com/sports/2005/5/4/119110) reuse Denver’s skyline. These locations keep their own address checks.
- **Pittsburgh** includes [Acrisure Stadium](https://pittsburghpanthers.com/facilities/acrisure-stadium/71) and [PPG Paints Arena](https://www.nhl.com/penguins/news/pittsburgh-penguins-home-to-become-ppg-paints-arena-282363202), including the former Heinz Field and CONSOL Energy Center names.
- [MLB venue records](https://statsapi.mlb.com/api/v1/venues?venueIds=2680,19,31&hydrate=location) identify Petco Park (2680), Coors Field (19) and PNC Park (31). A conflicting name or location keeps the sport fallback. PNC Arena does not select Pittsburgh.

## Linux review

Qt 6.12.1 passed all 18 test groups and the 9 groups available without the Go helper, D-Bus or LayerShell. The market, sport and location-change tests passed at 150% scaling. All four original demo captures matched pixel for pixel. We reviewed 30 final captures across 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, including hidden scores and high contrast.

[Playback and recording](../../tests/live_audio.cpp) stayed connected to separate local streams through two passes across all 16 markets. The first pass waits for each fade and forces eviction from the eight-entry glass cache. The second interrupts transitions and checks the visible glass samples against the first pass.

The three PNGs total 7,634,993 bytes. The unpackaged Linux release executable grew from 115,600,088 to 123,235,032 bytes (+7.28 MiB). Across the same 14 market cases, median peak resident memory was essentially unchanged at 195,332 KiB before and 195,324 KiB after. All 17 cases in the new build reached a median of 206.3 MiB. Each median uses three fresh offscreen test processes without captures or an audio helper. These numbers include Qt and the test fixtures. Packaged size, long-session memory and native Windows and macOS rendering remain separate checks.

To regenerate the individual captures from a release build, run

```sh
mkdir -p build/batch4/final
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  SPORTS_TEST_CAPTURES="$PWD/build/batch4/final" SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  ./build/live_score_tests marketScenes:san-diego marketScenes:denver marketScenes:pittsburgh
```

## Production prompts

Use the [outdoor brief v1](phase8-prompts.md#outdoor-brief-v1), one space and the corresponding location text. Only the river-level Pittsburgh image ships with the app.

### San Diego

San Diego, Southern California at blue hour, view across San Diego Bay from Coronado Ferry Landing. Distinctive twin stepped glass towers of the Manchester Grand Hyatt on the left, with their dark blue steep hipped pyramidal caps and sunlit western edges, a line of elegant waterfront palms, a small sparkling marina. The two gently curved mirrored towers of the Marriott Marquis and the low graceful white sail roof of the convention center catching warm sunset light to the right. A small group of tall dark feathery California fan palms naturally frames only the extreme right edge from the near shore, their crowns fully in frame near the upper right, never in the middle. A subtle coral apricot sunset afterglow in an open band of sky above the city in the center. Keep composition HIGH: high-rise tops at 9 to 14 percent down, waterfront at 33 percent down the image. The lower two thirds are calm wide open blue Pacific bay with the long shimmering rich gold and indigo reflections of the buildings, a single small white sailboat off-center at far left. Clear ocean air, vivid delicate photographic detail. No bridges, no Boston, no mountains, no labels, no beach resort, no oversized boats.

### Denver

Denver, Colorado from City Park looking west across Ferril Lake to the instantly recognizable downtown skyline and snowy Front Range of the Rocky Mountains at dusk. Wide low bands of distant craggy snow-dusted mountain ridges, layered lavender and rose in the alpine evening light, distinctly visible in the open space LEFT of the downtown core. Coppery sunset reflected on the distinctive dark reddish cash-register-shaped curved stepped crown of Denver's Wells Fargo Center on the right half, tall lit office towers with fine details grouped toward the right, no skyscraper dead center. On the left edge the small historic City Park pavilion with red tiled roof and two little square towers lights up amid trees. A belt of rich dark green cottonwoods along the lake shore catching the last gold sunlight, deep blue rippling lake with golden city reflections and wispy reeds near the bottom corners. The eye should be drawn to the mountains and Denver, not the water. Place all of the mountains, city and architecture HIGH in frame: jagged peaks clearly visible against sunset sky at 14 percent down, towers peak 10 percent down, tree line at 30 percent down, shoreline by 35 percent. Lower two thirds mostly calm dark lake. A vivid but believable Colorado sunset. No ocean, no boats, no bridge, no Boston, no lettering.

### Pittsburgh · selected

Pittsburgh, Pennsylvania. A wide river-level postcard view up the Ohio River toward downtown Pittsburgh's Golden Triangle at twilight, camera close to the water. Match the reference's very HIGH horizon. Only the TOP THIRD of the photograph contains ALL the city, land, bridge and sky. The LOWER TWO THIRDS must be entirely broad calm flowing deep navy river with very long glimmering coral and gold light reflections, no shore, structures, trees, rocks or boats in the foreground. Crowning the upper RIGHT edge of the picture at 85% across, the distinctive tall black flat-topped US Steel Tower and glittering glass castle spires of PPG Place, rooftops starting at 8 percent down the frame, clustering on the right. Upper LEFT side shows one very prominent iconic warm yellow Pittsburgh arched through-steel Fort Duquesne Bridge spanning the left third of the picture, lit lamps along its horizontal deck, the arch rising to 18 percent from the top. Where it meets the point to the right of the bridge a single very well defined bright white slender jet of the Point State Park fountain above the green sliver of the riverfront. Distant low western Pennsylvania forested hills sprinkled with warm lights. The entire waterfront is an almost horizontal slim line of dazzling gold light across the image 32 percent down from the top. Above, quiet open sky at center, striking brushed coral and violet twilight afterglow without a sun disk. Blue hour, extraordinary detail. The whole city, fountain and golden arch must fit ABOVE the top third waterline. No aerial shot, no nearby highway, no Boston, no letters.

### Pittsburgh · first candidate

Pittsburgh, Pennsylvania, the classic elevated panorama looking down from Mount Washington at the Golden Triangle at blue hour, a city of rivers and yellow steel bridges. On the RIGHT the dense downtown skyline with the dark flat topped US Steel Tower and the distinctive reflective glass pointed neo-Gothic crown of PPG Place, spires caught in golden light. The wedge-shaped lush green Point State Park tapers left to its single bright slender white fountain at the river confluence, near the LEFT third. Beyond it, distant low forested hills and amber lights of the North Shore recede in atmospheric layers. A brilliantly lit Pittsburgh yellow steel tied-arch Fort Pitt Bridge with strong architectural detail crosses the Monongahela on a gentle diagonal from left foreground towards downtown on the right. Several tiny yellow bridges in the distance on the Allegheny. HIGH composition: tallest rooftops about 9 percent down the frame, skyline base 27 percent down, the entire point with its fountain and the main yellow arch visible within the top 40 percent. Soft and luminous open sunset sky behind upper center. Lower portion full of flowing dark blue river water with long shimmering trails of golden yellow, a gently curving riverside expressway with amber lights and deep blue-black leafy hillside near the bottom framing this atmospheric overlook. No ocean, no mountains, no boats, no Boston, no text.
