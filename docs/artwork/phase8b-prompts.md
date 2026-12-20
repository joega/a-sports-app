# Los Angeles and London · Phase 8B

[Radio](phase8b-radio.jpg) · [Following](phase8b-games.jpg) · [Compact](phase8b-compact.jpg)

## Art direction and review

The built-in image generator used [Boston](../../assets/scenes/boston.png) as the sole visual reference for each candidate. Both selected files are the unmodified 1402 × 1122 PNGs. They are artistic interpretations of the skyline. Qt adds the station art, team marks, scores and glass panels at runtime.

| Image | Radio fixture | Game fixture | Framing decision |
| --- | --- | --- | --- |
| [Los Angeles](../../assets/scenes/los-angeles.png) | AM 570 LA Sports | 49ers at Rams | The second candidate lifts Griffith Observatory and the downtown towers clear of the player. |
| [London](../../assets/scenes/london.png) | BBC Radio 5 Live | Tottenham at Arsenal | The Shard and Tower Bridge leave open sky behind the score. |

The [catalog](../../ui/SceneCatalog.js) takes 22% of the vertical overflow from the top in full view and none in compact. Game views darken the skyline behind the teams and status text. Radio retains the original brighter grade. The two assets total 5,420,957 bytes (5.17 MiB). The Linux release executable grew from 89,271,000 to 94,698,200 bytes. These are unpackaged build sizes.

The Linux Qt 6.12.1 review used synthetic matchups and temporary profiles with polling disabled. The [market tests](../../tests/live_scores.cpp) visit all 16 covered stations in Radio and Library. They also check that moving a protected game between markets changes the art without revealing the score. [Audio tests](../../tests/live_audio.cpp) use a custom Portland station for the unknown-city case. To reproduce the new captures from the project root after building, run

```sh
mkdir -p build/phase8b/review
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  SPORTS_TEST_CAPTURES="$PWD/build/phase8b/review" SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  ./build/live_score_tests marketScenes:los-angeles marketScenes:london gameLocationChanges
```

## Geographic scope

The [resolver](../../ui/Scenes.js) matches venue data separately from radio city names. The list is intentionally conservative and can expand as new feed labels are verified.

- The Los Angeles game market includes [SoFi Stadium in Inglewood](https://www.sofistadium.com/connect), Carson and Pasadena. It also includes Anaheim for [Angel Stadium](https://www.mlb.com/angels/ballpark/transportation) and [Honda Center](https://www.hondacenter.com/hondacenter/contact). An unfamiliar venue with only “Pasadena, US” stays on the sport fallback.
- A London ground may list a district. [Brentford FC](https://events.brentfordfc.com/how-to-find-us/) identifies its ground in West London. Both Brentford and London match Gtech Community Stadium. The same principle applies to Tottenham and Wembley. The app rejects conflicting addresses even when the venue name matches.
- [MLB StatsAPI venue records](https://statsapi.mlb.com/api/v1/venues?venueIds=17,3289,22,3,3313,4&hydrate=location) identify Wrigley Field, Citi Field, Dodger Stadium, Fenway Park, Yankee Stadium and Rate Field. IDs are scoped to this provider. Neither the artwork nor location matching requires a new network call.

## Production prompts

Use the [outdoor brief v1](phase8-prompts.md#outdoor-brief-v1), one space and the corresponding location text. Each candidate used the same Boston reference.

### Los Angeles · selected

Los Angeles, California in glowing twilight. A wide photographed panorama from Griffith Park high above the vast sparkling warm sea of the LA basin, looking across the illuminated Griffith Observatory on the LEFT to the distinctive downtown Los Angeles skyline way over on the RIGHT. Critical framing: extremely HIGH HORIZON just one quarter from the TOP of this image, exactly like the reference. Put ALL the architecture in the UPPER THIRD of the frame. The famous art deco Griffith Observatory, cream colored with one large dark copper dome and two smaller flanking domes, sits up high on a wooded cliff on the LEFT, fully visible and warmly lit between 10 and 31 percent down the photo. The iconic tiered round US Bank Tower and illuminated sail-and-spire of the Wilshire Grand with the rest of the downtown LA skyscrapers rise up high on the RIGHT into a dark violet sky, distant layered ridges behind them. Quiet richly colored negative space between the two groups of buildings. The sky ONLY takes up the top QUARTER. Fill the entire LOWER TWO THIRDS with an atmospheric softly receding expanse of golden lights and shadowy hills, roads, trees and a few dark fan palm silhouettes in foreground. Sunset glows in streaks of coral and peach near horizon, dusky indigo shadows, rich deep navy. No water, no Boston landmarks, no sign, no people, no lettering or graphics. A believable elevated travel photograph.

### London · selected

London, England. A spectacular real view along the River Thames at blue hour, looking west toward the iconic Tower Bridge from downstream with a very slight bend in the river. In the LEFT quarter is the unmistakable tall triangular glass spire of the Shard on the south bank, warm London buildings at its feet. The signature two ornate stone Gothic towers of Tower Bridge lit up in amber, its light blue suspended trusses and elegant blue-white links stretch from just right of center toward the far right. Keep the entire bridge deck at 34 percent down from the top and the two towers in the right half. The top central area is quiet violet sky above a low luminous coral horizon. Use the same high horizon as Boston: all key landmarks in the upper 38 percent of the photograph. Rich dark rippling Thames fills the lower 62 percent, reflecting long streaks of golden light, a small distant river boat. Realistic proportions, hazy distance. No Boston architecture, no clock tower, Ferris wheel or other inserted sights, no lettering. Make this a vivid real London dusk, with the sun itself just out of sight.

### Los Angeles · alternate

The glass panels obscured the lower part of the observatory and most of downtown in the first full-size game capture. This candidate stays out of the bundle.

Los Angeles, California. A majestic high view across Los Angeles from the hills in Griffith Park at the end of sunset. Photograph the famous cream Art Deco Griffith Observatory, with a big dark copper dome flanked by two smaller domes, bathed in soft golden light atop the dark ridge, entirely in the LEFT third, its dome at 23 percent down from the top and its terrace at 36 percent down. On the RIGHT third, the unmistakable cluster of distant Downtown LA towers rising into the sunset, with the tiered cylindrical crown of US Bank Tower and the luminous taper and needle of Wilshire Grand. Photographic telephoto compression, city lights recede into the warm Southern California haze, subtle silhouettes of layered mountains on the horizon, coral streaks under dark indigo sky. Delicate fan palm silhouettes near the edges. A beautiful wide valley of dense twinkling golden street grids amongst dark trees and shadowy chaparral hills fills the lower 60 percent. All key features must be visible in the TOP 38 percent as the lower half will be partly covered. The center needs clear relatively dark sky. No water or river, no Hollywood sign, no lettering anywhere, no Boston buildings, no close people. Capture a sense of place, realism and the special glow of California at blue hour.
