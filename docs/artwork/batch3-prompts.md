# Skyline batch 3 · December 20, 2026

[Radio](batch3-radio.jpg) · [Following](batch3-games.jpg) · [Compact](batch3-compact.jpg)

These Qt captures show sample games. Read each sheet from left to right, with Montréal and Detroit above Seattle and Minneapolis. Seven more stations bring Radio and Library coverage to 29 of 37 across 13 markets.

| Saved artwork | Stations | Game used for review | Landmark framing |
| --- | --- | --- | --- |
| [Montréal](../../assets/scenes/montreal.png) | CKGM | Maple Leafs at Canadiens | Downtown and the Old Port wheel frame the score on opposite sides of the river view. |
| [Detroit](../../assets/scenes/detroit.png) | WXYT-FM, WWJ-AM | Guardians at Tigers | The Renaissance Center stands to the right of the score with the older towers to the left. |
| [Seattle](../../assets/scenes/seattle.png) | KIRO-AM, KUOW | 49ers at Seahawks | The Space Needle stays to the left of the visiting team logo and Mount Rainier rises on the right. |
| [Minneapolis](../../assets/scenes/minneapolis.png) | KFXN-FM, KNOW | Nuggets at Timberwolves | The first framing hid the Stone Arch Bridge behind the glass. The second raises the arches above the game list and leaves room for reflections in compact mode. |

The built-in image generator used [Boston](../../assets/scenes/boston.png) as the sole style reference for each of these artistic interpretations. All four selected PNGs are unmodified at 1402 × 1122. The [catalog](../../ui/SceneCatalog.js) uses the existing city tint. It crops 22% of any vertical overflow from the top in full mode and none in compact.

## Location evidence

The [resolver](../../ui/Scenes.js) uses the station’s city for Radio and Library. For a featured game it checks the actual site independently of the selected station. The [tests](../../scores/tests/tst_Scenes.qml) cover accents, punctuation, ambiguous names and conflicting locations.

- **Montréal** and Montreal both match. [Centre Bell](https://www.nhl.com/canadiens/news/the-bell-centre-turns-30-mar-20-2026) and [Stade Saputo](https://www.cfmontreal.com/stade/stade-saputo) also match their English names.
- **Detroit** includes [Little Caesars Arena](https://www.nhl.com/news/detroit-red-wings-little-caesars-arena-more-than-new-home-290856614) and [Ford Field](https://www.detroitlions.com/game-day/).
- **Seattle** covers [Lumen Field](https://www.seahawks.com/team/facilities/lumen-field/), [Climate Pledge Arena](https://www.nhl.com/news/climate-pledge-arena-home-to-seattle-nhl-expansion-team-317264152) and [T-Mobile Park](https://www.mlb.com/mariners/history/ballparks), including the former Safeco Field name.
- **Minneapolis** covers [Target Center](https://www.nba.com/timberwolves/groups/faq) and [U.S. Bank Stadium](https://www.vikings.com/stadium/gameday-guide). St. Paul shares this skyline for [Allianz Field](https://www.mnufc.com/stadium/) and [Grand Casino Arena](https://www.nhl.com/wild/news/minnesota-sports-entertainment-and-grand-casino-announce-arena-naming-rights-partnership-063025). Use `St. Paul, MN` for a custom station because the city name alone is ambiguous.
- [MLB venue records](https://statsapi.mlb.com/api/v1/venues?venueIds=2394,680,3312&hydrate=location) identify Comerica Park (2394), T-Mobile Park (680) and Target Field (3312). [Several venues share the name Olympic Stadium](https://statsapi.mlb.com/api/v1/venues?venueIds=24,4879,5209&hydrate=location). The name alone keeps the sport fallback. A matching location or MLB identifier distinguishes Montréal (24) and Detroit (5209).

## Linux review

Qt 6.12.1 passed all 18 test groups and the 9 groups available without the Go helper, D-Bus or LayerShell. Market, sport and location-change checks passed at 150% scaling. The four original demo captures matched pixel for pixel. We checked 40 new captures across 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, including hidden scores and high contrast.

[Playback and recording](../../tests/live_audio.cpp) stayed connected to separate local streams through two passes across 13 skylines. The first pass completes each fade and exceeds the eight-entry glass cache. The second interrupts transitions and checks the glass samples against the first pass.

The four PNGs total 10,361,964 bytes. The unpackaged Linux release executable grew from 105,237,208 to 115,600,088 bytes (+9.88 MiB). For the same ten market cases, median peak resident memory rose from 179.7 to 181.2 MiB. All fourteen cases on the new build reached 191.9 MiB. Each median uses three fresh offscreen test processes without captures or an audio helper. These measurements include Qt and the fixtures. Packaged size, long-session memory and native Windows and macOS rendering still need separate checks.

To regenerate the individual captures from a release build, run

```sh
mkdir -p build/batch3/review
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  SPORTS_TEST_CAPTURES="$PWD/build/batch3/review" SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  ./build/live_score_tests marketScenes:montreal marketScenes:detroit marketScenes:seattle marketScenes:minneapolis
```

## Production prompts

Use the [outdoor brief v1](phase8-prompts.md#outdoor-brief-v1), one space and the corresponding location text. Only the selected Minneapolis image ships with the app.

### Montréal

Montréal, Québec, Canada, at blue hour, a majestic true-to-place Old Port panorama from across the Saint Lawrence River towards Old Montréal. Show the modern downtown skyline grouped on the LEFT, including the distinctive lit crown of the tall blue postmodern 1000 de La Gauchetière and the cruciform Place Ville Marie, with the subtle wooded silhouette of Mount Royal behind. Stone historic façades, a silver dome of Marché Bonsecours, a low band of golden port lights and dark trees along the shore. On the FAR RIGHT, near 87 percent across, one unmistakable complete delicate white luminous La Grande Roue de Montréal Ferris wheel, an elegant circle with slender spokes and small gondolas rising over the quays. Do not let the wheel touch the border. Soft open violet sky behind the upper center, coral apricot striated clouds toward the horizon. Use the high horizon of the Boston reference: the ENTIRE skyline and the entire wheel are in the UPPER THIRD, skyline tops between 9 and 16 percent down, shoreline at 34 percent down the frame. In the LOWER TWO THIRDS only broad blue gently rippling St Lawrence River water with a few elongated sunset reflections, golden pin lights trailing into rich deep navy. Calm summer dusk, extremely fine photographic detail. No bridges, no mountains other than low Mount Royal, no Boston architecture, no lettering or logos.

### Detroit

Detroit, Michigan at dusk, expansive photographic riverfront panorama looking toward downtown from Windsor, Ontario. To the RIGHT, near 86 percent of the width, the iconic classic Renaissance Center grouping of glassy round dark cylindrical skyscrapers, taller central round tower with a narrow glowing silver rim, the surrounding stepped lower cylinders with warm ribbon lights. On the LEFT third the layered historic Detroit downtown, intricate golden neo-Gothic crown and spires of the honey-colored Guardian Building and the distinctive slender tiered Art Deco Penobscot Building with its red beacon, plus the modern rectangular reflective glass Hudson's tower. Dark trees, waterfront promenade lights and low stone façades at the waterline. Leave the upper center a soft indigo sky above a glowing band of coral sunset clouds. A HIGH horizon with all buildings in the TOP THIRD: towers rise from the waterline at 34 percent down from the top and their tops sit between 8 and 15 percent down. The LOWER TWO THIRDS are the broad Detroit River reflecting orange and gold city lights and cool streaks of violet on deep navy ripples, with one small distant dark long Great Lakes freighter. Classic Motor City on a clear late summer evening. No car company logos, no names or text, no Boston structures, no hills or suspension bridges. Do not duplicate the round tower group.

### Seattle

Seattle, Washington. The beloved photographic view of Seattle from Kerry Park at twilight. The complete, instantly unmistakable Space Needle with slender curved white tripod legs and the elegant saucer observation deck, warm illuminated windows, one spire. Place it close to the LEFT edge, its axis only 11 percent of the frame width from the left edge. Top of antenna at 6 percent down, feet in the city at 34 percent down. A layered cluster of downtown dark glass skyscrapers including Columbia Center and the white arches of the Pacific Science Center low among the buildings. Set the real distant broad snow-capped silhouette of Mount Rainier well apart on the RIGHT third, rising above the soft Pacific Northwest haze, blue shadows and a rosy glow on its white summit. A natural, modestly compressed view of the mountain at city scale. Quiet indigo sky behind the top center, warm pink wisps and a streaked apricot horizon. The ENTIRE distinctive skyline and peak belong HIGH UP in the TOP THIRD of the frame. Lower TWO THIRDS filled with the richly textured foreground of Queen Anne's dark evergreen treetops, softly sparkling city streets, warm windows, descending urban hillside and a wedge of Elliott Bay with a tiny ferry off to the right. No Boston buildings, no second observation tower, no bridges, no writing or logos. A luminous believable Pacific Northwest evening.

### Minneapolis · selected

Minneapolis, Minnesota. Panoramic elevated view looking upriver across the broad Mississippi towards the downtown Minneapolis skyline at blue hour with Stone Arch Bridge in the middle distance. HIGH HORIZON is essential. Keep both skyline AND all the warm glowing stone arches entirely in the TOP ONE THIRD. The LOWER TWO THIRDS of the entire photo must be ONLY dark blue gently rippling water with gold, coral and amber reflections leading to the far bank. No foreground buildings, no near bridge, no foreground objects. Row of softly illuminated historic brick flour mill buildings at the LEFT with trees and dark window grids. In the RIGHT third the Minneapolis skyline includes the tall golden stepped Art Deco Wells Fargo Center crown, blue-black faceted IDS Center with tiny rooftop antennas, and the unmistakable sleek blue Capella Tower topped by a tilted disc of white light. Spires 8 percent down from TOP, skyline base 24 percent down from top. Historic Stone Arch Bridge with a long row of repeated closely spaced rounded limestone arches extends almost horizontally across the picture, gently receding from left to right. Bridge deck 26 percent down from the TOP, feet of the warm amber-lit arches at the water's surface ONLY ONE THIRD down from the TOP. Entirely visible brick arches above the river with warm reflections below, shallow diagonal view. Soft coral streaks of sunset in deep indigo sky, calm open sky at upper center. No cars, signage, suspension cables, lettering, hills, logos, or Boston landmarks. One realistic and striking Minnesota summer dusk photograph.

### Minneapolis · first candidate

Minneapolis, Minnesota. Dramatic summer blue-hour panorama looking toward downtown Minneapolis from the east bank of the Mississippi. In the LEFT third a lit row of historic brick flour mills along the river, gold window lights between trees. Across the RIGHT third group the signature downtown skyline with the elegant amber Art Deco stepped, brightly illuminated pyramidal crown of Wells Fargo Center, dark rectangular faceted IDS Center with roof antennas and curved glass Capella Tower with its distinctive luminous crown like a tilted open halo. A single long sweeping diagonal of the iconic low Stone Arch Bridge reaches from the near LEFT edge, arcing subtly across toward the historic mill district and downtown on the RIGHT, many small repetitive warm limestone masonry arches, softly lit with amber lamps along a thin straight pedestrian deck. No cars or suspension cables. Fit the landmark towers and the distinctive repeated arches HIGH, entirely in the TOP 38 percent. Tower tips at 8-12 percent down from the top, distant tree line 27 percent down, bridge deck 30 percent down, feet of the arches meet water at 38 percent down. Quiet open violet sky at upper center. The lower 60 percent a wide rich navy Mississippi River with finely rippled long gold and coral light reflections and subtle turbulent streaks of current, dark tree leaves just in the lower corners. Realistic Great Lakes Midwest dusk, a ribbon of warm sunset light and coral clouds, no mountains, no Boston landmarks, no lettering, signage, logo or text on any building.
