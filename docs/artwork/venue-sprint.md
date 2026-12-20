# Phase 8 · City and venue artwork

**All 37 bundled stations have local artwork on Linux.** [Compare all 19 markets in Radio](station-skylines.jpg). Game views reuse the same local art across sports. Three buildings keep four signature sport configurations. Boston and Fenway remain the visual references. [Phase 8D](phase8d.md) keeps the collection offline and cuts the compressed Linux package by 35.6%.

- **New York and Chicago** · [Skylines](phase8-cities.jpg) · [Following](phase8-venues.jpg) · [Compact](phase8-compact.jpg) · [Production prompts](phase8-prompts.md)
- **Los Angeles and London** · [Skylines](phase8b-radio.jpg) · [Following](phase8b-games.jpg) · [Compact](phase8b-compact.jpg) · [Production prompts and locations](phase8b-prompts.md)
- **Dallas–Fort Worth, Toronto, Atlanta and Philadelphia** · [Skylines](batch2-radio.jpg) · [Following](batch2-games.jpg) · [Compact](batch2-compact.jpg) · [Production prompts and locations](batch2-prompts.md)
- **Montréal, Detroit, Seattle and Minneapolis** · [Skylines](batch3-radio.jpg) · [Following](batch3-games.jpg) · [Compact](batch3-compact.jpg) · [Production prompts and locations](batch3-prompts.md)
- **San Diego, Denver and Pittsburgh** · [Skylines](batch4-radio.jpg) · [Following](batch4-games.jpg) · [Compact](batch4-compact.jpg) · [Production prompts and locations](batch4-prompts.md)
- **Columbus, Cleveland and Dublin** · [Skylines](batch5-radio.jpg) · [Following](batch5-games.jpg) · [Compact](batch5-compact.jpg) · [Production prompts and locations](batch5-prompts.md)

## City-first selection

Radio and Library follow the selected station. Following and compact use the featured game’s actual site, even when listening to another city. The [resolver](../../ui/Scenes.js) considers provider-specific venue IDs, names and address fields. It never infers a building from the home team.

1. Keep Fenway Park and Yankee Stadium for baseball and the United Center for hockey and basketball.
2. Otherwise use the verified game market. One skyline can serve many different leagues and nearby venues.
3. Use the generic sport background for an unknown market, conflicting location or neutral site. If the skyline file fails to decode, the game gets its sport and the station gets the gradient.

The original [full](phase8-options-full.jpg) and [compact](phase8-options-compact.jpg) comparisons show why a few signature venues remain. The right column used a temporary city override. The app has no manual scenery setting.

## City batches

One skyline serves every station in a market. The [bundled directory](../../audio/stations.json) contains 37 stations in 19 markets. The [Qt market tests](../../tests/live_scores.cpp) compare the station IDs in the test cases against the bundled directory and check each station’s offline skyline in both Radio and Library.

| Batch | New markets and station counts | New stations | Total with a skyline |
| --- | --- | ---: | ---: |
| Existing | Boston (4) | 4 | 4/37 · 11% |
| 1 ✓ | New York (4), Los Angeles (3), Chicago (2), London (3) | 12 | 16/37 · 43% |
| 2 ✓ | Dallas–Fort Worth (1), Toronto (2), Atlanta (1), Philadelphia (2) | 6 | 22/37 · 59% |
| 3 ✓ | Montréal (1), Detroit (2), Seattle (2), Minneapolis (2) | 7 | 29/37 · 78% |
| 4 ✓ | San Diego (2), Denver (2), Pittsburgh (1) | 5 | 34/37 · 92% |
| 5 ✓ | Columbus (1), Cleveland (1), Dublin (1) | 3 | 37/37 · 100% |

These are broad population tiers among markets with bundled stations. The percentages measure catalog coverage. We have no listening-share data. Use favorite stations and actual feedback to break ties. Recount when the station directory changes. Include custom stations with an unambiguous city match without counting them in the denominator.

Population references use different regional boundaries, so avoid precision rankings across countries. See the [US Census metro estimates](https://www.census.gov/data/datasets/time-series/demo/popest/2020s-total-metro-and-micro-statistical-areas.html), [Statistics Canada metro estimates](https://www150.statcan.gc.ca/t1/tbl1/en/tv.action?pid=1710014801), [ONS London profile](https://www.ons.gov.uk/visualisations/areas/E12000007) and [Ireland CSO regional estimates](https://www.cso.ie/en/releasesandpublications/ep/p-pme/populationandmigrationestimatesapril2026/keyfindings/).

## Skyline batch 2

- [x] Added six stations across four new markets, including both Toronto sports stations. Matched the game site independently of the selected station and checked ambiguous addresses with the [scene tests](../../scores/tests/tst_Scenes.qml).
- [x] Reviewed the four skylines in Qt. Reframed Toronto to keep the CN Tower visible next to the away crest. Cycled all nine cities twice while listening and recording. See [measurements and review notes](batch2-prompts.md#linux-review).

## Skyline batch 3

- [x] Added seven stations. Both Montréal and Montreal match. St. Paul, Minnesota shares the Minneapolis skyline. The game resolver requires a location or a matching MLB ID to distinguish venues named Olympic Stadium.
- [x] Reviewed 40 Qt captures and selected a higher framing of the Stone Arch Bridge for Minneapolis. Cycled all 13 markets twice during playback and recording. See [measurements and review notes](batch3-prompts.md#linux-review).

## Skyline batch 4

- [x] Added five stations. For games, San Diego covers La Jolla and Denver covers Commerce City and Boulder. Pittsburgh’s PNC Park and Raleigh’s PNC Arena stay distinct.
- [x] Checked 30 Qt captures and compared two Pittsburgh views. The river-level view keeps the yellow arch in frame above the player at 360 × 240. Cycled all 16 cities twice during playback and recording. See [measurements and review notes](batch4-prompts.md#linux-review).

## Skyline batch 5

- [x] Completed the directory with WBNS-FM, WKRK-FM and Off The Ball. Qualified names distinguish Dublin, Ireland from US cities. The game resolver keeps the sport fallback for conflicting addresses and neutral sites.
- [x] Compared two views of Columbus and chose the one with LeVeque Tower clear of the home crest. Checked [all 19 Radio headers](station-skylines.jpg) together and cycled through every skyline twice during playback and recording. See [measurements and review notes](batch5-prompts.md#linux-review).

## First sprint

- [x] **8A · New York and Chicago.** Compared two candidates each for Manhattan and Yankee Stadium against Boston and Fenway. Repeated the style in Chicago and matched the United Center bowl across ice and hardwood. The [scene catalog](../../ui/SceneCatalog.js) stores framing, fallback and tint. The [resolver](../../ui/Scenes.js) owns market aliases and venue matching.
- [x] **8B · Complete the four new skylines.** Los Angeles and London added six stations. Verified all 12 new stations and four Boston stations in both Radio and Library. The city-first game rules cover all eight leagues. See [review notes](phase8b-prompts.md).
- [ ] **8C · Review the venue shortlist.** The original five-sport pilot has three new game views. Decide whether SoFi and Emirates warrant the remaining two images after testing skyline reuse.
- [x] **8D · Linux packaging.** Compared three formats and selected JPEG for 25 scenes, PNG for three demo references and verified lossless WebP for raster marks where smaller. The [measurements](phase8d.md) and [comparison sheet](phase8d-comparison.png) cover all 19 markets and representative image details.

| Market | Radio art direction | Game scene and recognition test |
| --- | --- | --- |
| New York | Manhattan at sunset across the river, lights reflected in the foreground | [Yankee Stadium](https://www.mlb.com/cut4/30fieldsin30days-yankee-stadium-c201123426) · MLB. Keep its white frieze visible at the rim. Check a Mets game elsewhere never gets this art. |
| Los Angeles | Downtown towers against layered hills and warm haze | [SoFi Stadium](https://www.sofistadium.com/a-z-guide) · NFL. Preserve the canopy and suspended board silhouette. Reuse one football setup for both tenants. |
| Chicago | River bridges and lit towers at blue hour | [United Center](https://www.unitedcenter.com/venue/introduction-history/) · NHL and NBA. Match the bowl, roof and camera, then render separate ice and hardwood views. |
| London | Thames bend and a recognizable bridge in warm dusk light | [Emirates Stadium](https://www.arsenal.com/meetings-and-events/pitch-events) · Premier League. Check the roofline and seating geometry. Other London clubs keep their own venue rules. |

**Keep the queues separate.** Keep new station markets independent of venue work. Review only standout venues that add recognizable detail in compact mode. Sort venue work by the largest remaining sports markets, including teams outside the radio directory. Use the number of covered teams and followed matchups to break ties. Assign suburban venues to a market for planning and keep their actual location for matching.

## Cover all eight leagues

The picker has 269 entries. Track stations, teams with verified home mappings, distinct venues and approved sport views separately. Multiple teams can share a venue, one venue can host multiple sports, and a team can split home dates. Maintain a row per venue and sport with an owner, reference date, status, aliases, known tenant IDs, source links, image, crop settings and review captures.

| League | Picker entries | First coverage or validation case |
| --- | ---: | --- |
| MLB | 30 | Fenway and Yankee Stadium. Compare both parks in full and compact. Test ESPN and MLB fallback names. |
| NFL | 32 | SoFi with two home teams. Later add the football configuration at Gillette. |
| NHL | 32 | United Center ice, then shared-building checks at [TD Garden](https://www.tdgarden.com/about-td-garden). |
| NBA | 30 | Match the NHL architecture at those arenas and switch to hardwood. |
| Premier League | 20 | Emirates first. Verify which London ground hosts the game. Include Manchester City in the venue queue independently of London radio. |
| MLS | 30 | Reviewed Toronto FC at BMO Field in [batch 2](batch2-games.jpg). Test a soccer layout at [Gillette](https://www.gillettestadium.com/overview/) separately from football when the feed identifies it. |
| College football | 45 | Use [Boston College’s Alumni Stadium](https://bceagles.com/facilities/alumni-stadium/2) as a campus reference. Test bowl games and ambiguous stadium names. |
| Men’s college basketball | 50 | Test [UConn’s split home schedule](https://uconnhuskies.com/news/2026/9/30/mens-basketball-uconn-announces-mbb-venue-splits-for-2026-27) in Storrs and Hartford. Keep tournaments and unknown opponents on the sport fallback. |

Include fixtures for all eight leagues in the first sprint, even where custom artwork is still queued. Give both college sports a first visual review in the next venue set. Track college coverage against the pinned picker, since the feed can include more schools.

## Art direction and review

Use the [existing scene prompts](scene-prompts.md) as the style reference and [current rendered screens](sport-scenes.jpg) as the comparison sheet. Version the shared brief. Attach the same approved reference images to each production run. Change only location, verified landmarks, camera and sport configuration. Avoid using the last generated image as the sole reference, which lets the look drift from batch to batch.

> A single full-bleed, photographic 5:4 scene at blue hour. Deep navy shadows, subtle violet midtones, warm coral or amber light, natural materials and believable scale. Level horizon, modest wide angle. Keep the upper center quiet behind the score, frame recognizable detail toward the sides, and let the lower foreground fall into shadow. No UI, readable signs, scores, advertising, logos, watermarks or close faces.

- **Outdoor venues** use an elevated spectator view, authentic field geometry and a restrained sunset. Preserve the architecture that distinguishes the site, even if the composition needs to be asymmetric.
- **Indoor venues** use cool roof light and warm concourse accents. Keep the light source plausible. Match the building between configurations and check goals, baskets, boards, lines and surface proportions.
- **Radio cities** use wider, unobstructed skyline views. Give each city one recognizable silhouette and check that the station artwork and waveform leave it visible. Keep the same time of day for this sprint.
- **Approval** requires two identifiable local features in the master and at least one visible through each main crop. Hide the labels and compare against a same-sport peer. Reject invented landmarks, architecture from another era, impossible sightlines, distracting screen content and washed-out text. Keep source notes and reuse rights alongside the approved prompt. Official links are factual references, not permission to redistribute photos.

## Phase 8A evidence

The [market tests](../../tests/live_scores.cpp) use isolated profiles, ten station IDs and four game fixtures. Set `SPORTS_TEST_CAPTURES` to an existing directory and run `live_score_tests marketScenes` with the offscreen Qt platform and software backend to refresh the individual PNGs. The review used the null-output helper via `SPORTS_TEST_HELPER`. Only the comparison sheets use a temporary city override.

- [Scene selection](../../scores/tests/tst_Scenes.qml) covers all eight leagues, including MLB StatsAPI IDs 3 and 3313. United Center uses the venue name, location when supplied and league. A Chicago team playing elsewhere never selects the arena by team ID alone.
- [Rendering tests](../../tests/ui.cpp) cover missing images, rapid changes and motion settings. [Audio tests](../../tests/live_audio.cpp) check that playback and a separate recording stay connected through scene changes. The four original demo captures were unchanged.
- The five new PNGs total 14,010,897 bytes (13.36 MiB). The local Linux executable grew from 75,238,384 to 89,271,000 bytes. These are build outputs, before installer compression. Native Windows and macOS checks, packaged format comparisons and peak-memory measurements remain open.

## Qt implementation and delivery

1. **Catalog.** Use reviewed, stable keys for cities and venue configurations. Store country and city aliases, provider-specific venue IDs where available, explicit name aliases, sport, resource path, dimensions, full and compact focal points and an optional tint preset. Support accented names, punctuation, sponsor changes and suffixes such as “· Boston, MA”. Never construct paths from feed text.
2. **Resolution.** Preserve provider IDs and neutral-site flags when available through normalization, [LiveCatalog](../../ui/LiveCatalog.qml) and spoiler masking. Prefer an exact provider ID plus sport, then an unambiguous normalized alias in context. Use a team only to disambiguate verified candidates. Never guess the building from the home team. Keep a known venue on a partial refresh of the same game, clear it on game change, and honor explicit venue changes or neutral status immediately.
3. **Views.** Following and compact use the featured game’s signature venue, verified market or sport background. Neutral sites and conflicting data keep the sport fallback. League browsing and detached scoreboards remain sport-based. Radio and Library use the selected station’s city, with the existing gradient for unknown markets. Keep city and game identity independent when listening to one market during another city’s game. Preserve the original demo scenes.
4. **Rendering.** Keep aspect ratios and anchors in the catalog and tints in [SceneBackdrop.qml](../../ui/SceneBackdrop.qml). Share one crop calculation with [glass cards](../../ui/GlassCard.qml) and their [C++ background samples](../../src/backend.cpp). Load only the current and incoming scenes. Wait for successful decode before fading, cancel stale requests, honor reduced motion and cap the per-thread blur cache. Missing or corrupt files must fall back without a blank frame.
5. **Delivery.** Keep all 28 scenes offline. The Qt 6.12.1 build packs 69.2 MiB of source PNGs into 27.4 MiB of scenes. Preserve the original files and use the [build encoder](../../tools/pack-artwork.cpp) for new artwork. Reassess optional downloads if the collection grows substantially.

## Batch acceptance checklist

- [x] Render a comparison sheet with the same fixture, logos and UI state for each candidate. Check Following, Radio, Library and compact as applicable at 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, plus 150% scaling. Review long names, high contrast, hidden scores and reduced motion.
- [x] Extend [scene tests](../../scores/tests/tst_Scenes.qml) for all eight leagues, shared buildings, alternate names, neutral sites, moved games, missing fields, unknown cities and corrupt artwork. Ensure original demo captures remain unchanged.
- [x] Cycle all 19 cities twice while playing and recording local streams, verify glass samples after eviction, and compare executable size and peak test memory with the prior batch. Verify offline artwork and record native OS checks still pending.
- [x] Compare PNG, JPEG and WebP in installed Linux packages, test missing codecs and measure startup, fades and memory under repeated switching.
- [ ] Run a multi-hour session to check for memory growth, stalls and flashes on native graphics backends. Verify the Windows and macOS packages.
- [x] Publish only approved images. Commit the updated catalog, reference notes, captures and coverage counts. Leave rejected images out of the bundle and keep the fallback active.
