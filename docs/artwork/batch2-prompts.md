# Skyline batch 2 · December 20, 2026

[Radio](batch2-radio.jpg) · [Following](batch2-games.jpg) · [Compact](batch2-compact.jpg)

The four backgrounds add six bundled stations. Radio and Library now cover 22 of 37 stations across nine markets. The sheets show actual Qt screens with sample scores. Each row reads left to right, starting with Dallas and Toronto, followed by Atlanta and Philadelphia.

| Artwork | Stations | Game used for review | Landmark framing |
| --- | --- | --- | --- |
| [Dallas–Fort Worth](../../assets/scenes/dallas.png) | KRLD-FM | Eagles at Cowboys | The bridge arch on the left and Reunion Tower on the right frame the score. One Dallas view serves both cities. |
| [Toronto](../../assets/scenes/toronto.png) | Sportsnet 590, TSN 1050 | CF Montréal at Toronto FC | The second candidate moves the CN Tower toward the left edge. The first put its observation deck behind the Montréal crest. |
| [Atlanta](../../assets/scenes/atlanta.png) | WZGC-FM | Phillies at Braves | The skyline rises above the trees. The illuminated crown on the right stays visible in the compact view. |
| [Philadelphia](../../assets/scenes/philadelphia.png) | WIP-FM, KYW-AM | Celtics at 76ers | The river leads into Center City with the towers on opposite sides of the score. |

The built-in image generator used [Boston](../../assets/scenes/boston.png) as the sole style reference in each run. These are artistic interpretations. All four selected PNGs are unmodified at 1402 × 1122. The [catalog](../../ui/SceneCatalog.js) uses the city tint and trims 22% of any vertical overflow from the top in full mode and none in compact. The app draws team artwork and controls separately.

## Location evidence

The [market resolver](../../ui/Scenes.js) uses a station’s city and country for radio. For games, it checks the actual venue and supplied address. Station and team identity cannot substitute for a missing game location. Ambiguous suburbs such as Arlington and Chester require a recognized venue or state. The [regression tests](../../scores/tests/tst_Scenes.qml) include conflicting country, state, name and ID cases.

- [MLB venue records](https://statsapi.mlb.com/api/v1/venues?venueIds=5325,14,4705,2681&hydrate=location) supply provider-specific IDs for Globe Life Field (5325), Rogers Centre (14), Truist Park (4705) and Citizens Bank Park (2681).
- **Dallas–Fort Worth** includes [AT&T Stadium in Arlington](https://attstadium.com/contact-us/), [FC Dallas in Frisco](https://www.fcdallas.com/stadium/directions), [American Airlines Center](https://www.americanairlinescenter.com/teams/) and [TCU in Fort Worth](https://gofrogs.com/sports/2018/7/13/facilities-tcu-facilities-football-html).
- **Toronto** includes [BMO Field](https://www.torontofc.ca/news/memorable-bmo-field-moments), [Scotiabank Arena](https://www.scotiabankarena.com/venue-information/about) and [Rogers Centre](https://www.mlb.com/bluejays/ballpark/information/history). BMO Stadium remains in the Los Angeles market.
- **Atlanta** includes [Truist Park](https://www.mlb.com/braves/history/ballpark), [Mercedes-Benz Stadium](https://www.mercedesbenzstadium.com/), [State Farm Arena](https://www.nba.com/news/hawks-opening-state-farm-arena) and [Bobby Dodd Stadium](https://ramblinwreck.com/facilities/bobby-dodd-stadium).
- **Philadelphia** includes [Xfinity Mobile Arena](https://www.xfinitymobilearena.com/plan-your-visit/directions), [Lincoln Financial Field](https://owlsports.com/facilities/lincoln-financial-field/17), [Subaru Park in Chester](https://www.philadelphiaunion.com/stadium/guide) and [Villanova’s Finneran Pavilion](https://villanova.com/sports/2024/8/5/finneran-pavilion.aspx).

## Linux review

Qt 6.12.1 passed all 18 test groups and all 9 groups in a build without the Go helper, D-Bus or LayerShell. The focused market, sport and relocation checks also passed with `QT_SCALE_FACTOR=1.5`. All four original demo captures were pixel-identical. The review covered 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, including hidden scores, contrast and motion settings.

[Playback and recording](../../tests/live_audio.cpp) ran on separate local connections during two passes across nine skylines. The first pass waits for each fade and forces eviction from the eight-entry glass cache. The second interrupts transitions and compares the visible layer’s sample with the first pass. Both streams stayed connected.

The four PNGs total 10,533,751 bytes. The unpackaged Linux release executable grew from 94,698,200 to 105,237,208 bytes. For a small memory check, we ran the same six original market rows in fresh offscreen `live_score_tests` processes without captures or an audio helper. Median peak resident memory across three runs was 166.8 MiB before and 167.6 MiB after. Running all ten rows in the new build reached a median of 178.8 MiB. These are test-process measurements, including Qt and test fixtures. Packaged size, long-session memory and native Windows and macOS rendering remain separate checks.

To regenerate the individual captures from a release build, run

```sh
mkdir -p build/batch2/review
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  SPORTS_TEST_CAPTURES="$PWD/build/batch2/review" SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  ./build/live_score_tests marketScenes:dallas marketScenes:toronto marketScenes:atlanta marketScenes:philadelphia
```

## Production prompts

Use the [outdoor brief v1](phase8-prompts.md#outdoor-brief-v1), one space and the corresponding location text. The first Toronto image remains outside the bundle.

### Dallas–Fort Worth

Dallas, Texas. Elevated expansive blue hour photograph toward downtown from WEST Dallas over the Trinity River floodplain. The unmistakable single great white parabolic arch of the Margaret Hunt Hill Bridge with its elegant web of fine white cables stands entirely on the LEFT side of the frame, warmly lit lamps on its gently receding road deck. On the RIGHT a true Dallas skyline with the angular crown of Fountain Place, the tall green pinstriped edges of Bank of America Plaza and the single distinctive open geodesic sphere of Reunion Tower on its simple long thin concrete column slightly separated on the right. Deep violet sky between skyline and arch behind the future score. All distinctive architecture is HIGH UP, tops at about 10 percent down from the top of the photo, skyline base and bridge deck at 31 percent, like the reference. A long horizontal warm band of sunset light with wispy coral clouds. Fill the LOWER TWO THIRDS with the leafy dark floodplain, trails of warm headlights across the low bridge and winding narrow Trinity River catching a long ribbon of reflected sunset and bridge lights. Open sweeping Texas air, richly detailed professional photographic cityscape. Only one arch, no duplicated landmarks, no Boston, no sea, no mountains, no large sailboats, no signs.

### Toronto · selected

Toronto, Ontario, Canada. Lake Ontario at blue hour looking directly at the Toronto skyline from Toronto Islands. CRITICAL asymmetric composition: Place the entire unmistakable slender CN Tower on the FAR LEFT near the left edge, its axis just 10% from the left border (x=140 out of 1402). Keep it entirely on screen. The needle tip is 8% down from top, glowing warm red ring on the observation pod, thin elegant shaft. It must stand clear and completely isolated against sky. Just LEFT of the CN Tower is the small low white closed roof of the Rogers Centre. Low illuminated waterfront between the single CN Tower on the FAR LEFT and the major cluster of Financial District skyscrapers on the RIGHT quarter. Dark indigo evening sky in upper center with beautiful coral clouds and golden light near the horizon. No other radio towers. Like the Boston reference, fit the whole city into the UPPER THIRD of the photograph, waterfront only 33% down from the top. The bottom TWO THIRDS of the frame are the foreground lake, a beautiful expanse of deep navy gently rippling water with golden and copper streaks of reflected lights and one small lit white Toronto ferry in the middle distance. Rich natural detail, luminous dusk. No Boston architecture, no bridges, no signs, no readable text, no logos.

### Atlanta

Atlanta, Georgia. A cinematic and recognizable photograph from Jackson Street Bridge looking west toward the downtown ATLANTA skyline at sunset. A spectacular ribbon of glowing car taillights and amber headlights on the gently curving divided Freedom Parkway winds down the center through dense deep blue shadowed tree canopies. The roadway is a graceful S that leads the eye from the dark bottom of the scene into a compact, illuminated skyline high on the horizon. Beautiful Atlanta's cylindrical reflective blue dark glass Westin Peachtree Plaza with a thin bright crown on the left third and the distinctive tall angular terraced triangular lit crown of 191 Peachtree's twin pentagonal cupolas and the pointed golden open lattice spire of Bank of America Plaza on the far RIGHT. Leave the center lower with soft violet sky. The skyline must sit HIGH: building tops 8 to 14 percent down from the TOP and bottoms 33 percent down, all architecture grouped high above the tree line. Fill lower TWO THIRDS with the glowing curving road, green hills, leafy trees and dark leafy shadows. Delicate coral strokes across an indigo sky, hazy warm peach-orange light behind downtown. A believable Georgia summer evening. No water, no river, no sea, no Boston landmarks, no highway signs or text, no logos, no mountains.

### Philadelphia

Philadelphia, Pennsylvania. Classic elevated evening view from South Street Bridge looking upriver across the Schuylkill River to Philadelphia's distinctive Center City skyline. Composition like the reference with architecture filling ONLY the top THIRD, high horizon. On the RIGHT side the beautiful recognizable asymmetrical pair of blue-glass One and Two Liberty Place skyscrapers with fluted pyramidal art deco crowns and fine spires and the taller, slender stepped Comcast Technology Center's vertical light beacon. On the LEFT nearer the river the prismatic angular silver blue FMC tower in University City, a cluster of smaller lit buildings and a tree lined west bank. A calm open center of soft violet-blue sky with luminous peach streaks. The low illuminated span of Walnut Street Bridge and golden streetlights across the upper third. The broad Schuylkill River leads into the skyline with the Schuylkill Banks pedestrian boardwalk curving toward the viewer on the RIGHT, warm pools of light and railings along the river's edge. All towers fully visible, tops around 9 percent down from TOP edge and skyline base at 31 percent, below that fill TWO THIRDS with deep navy rippling river, long amber and pink reflections and dark foliage. Twilight in Pennsylvania, vibrant, dignified and quietly cinematic. No recognizable lettering, no logos, no suspension bridge, no Boston architecture, no mountains, no close-up people.

### Toronto · rejected framing

Toronto, Ontario, Canada. A beautiful view from the Toronto Islands looking across the inner harbour to the downtown waterfront just after sunset. Unmistakable slender CN Tower rises from the LEFT quarter, needle fully included, illuminated observation pod with a fine red ring, the low pale round closed dome of Rogers Centre just to its left. The glass Financial District skyscrapers, including the white vertical First Canadian Place and dark gold reflecting towers, are clustered on the RIGHT third. Lower waterfront buildings between with pin lights, sky behind the upper center. Use this specific composition: only the UPPER THIRD contains the entire city, CN Tower tip at 6 percent down, tower base and waterfront at 34 percent. Long fine streaks of gold, apricot and coral reflect on gently rippled deep navy Lake Ontario in the lower TWO THIRDS of the photograph. A tiny white harbour ferry in middle distance, dark trees far along one side, beautifully atmospheric deep blue Canadian dusk with bright coral clouds and indigo sky, elegant and vibrant. Exact Toronto landmark silhouettes, just ONE CN tower, no bridges, no Boston landmarks, no logos or signs.
