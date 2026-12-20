# Phase 8 · City and venue artwork

**Start with New York, Los Angeles, Chicago and London.** Ship the four radio skylines first. Then use five game backgrounds from the same markets to test all five sports. Review the results in the app before scaling to the next cities.

The first sprint ends with nine approved new images, a repeatable way to add scenes and a tested fallback for every league. Boston and Fenway remain the visual references. The remaining batches form the backlog. This plan does not change the installed app.

## City batches

One skyline serves every station in a market. The [bundled directory](../../audio/stations.json) contains 37 stations in 19 markets. Boston already has artwork for four. Count a station as covered when Radio and Library can display its approved local scene offline.

| Batch | New markets and station counts | New stations | Total with a skyline |
| --- | --- | ---: | ---: |
| Existing | Boston (4) | 4 | 4/37 · 11% |
| 1 | New York (4), Los Angeles (3), Chicago (2), London (3) | 12 | 16/37 · 43% |
| 2 | Dallas–Fort Worth (1), Toronto (2), Atlanta (1), Philadelphia (2) | 6 | 22/37 · 59% |
| 3 | Montréal (1), Detroit (2), Seattle (2), Minneapolis (2) | 7 | 29/37 · 78% |
| 4 | San Diego (2), Denver (2), Pittsburgh (1) | 5 | 34/37 · 92% |
| 5 | Columbus (1), Cleveland (1), Dublin (1) | 3 | 37/37 · 100% |

These are broad population tiers among markets with bundled stations. The percentages measure catalog coverage. We have no listening-share data. Use favorite stations and actual feedback to break ties. Recount when the station directory changes. Include custom stations with an unambiguous city match without counting them in the denominator.

Population references use different regional boundaries, so avoid precision rankings across countries. See the [US Census metro estimates](https://www.census.gov/data/datasets/time-series/demo/popest/2020s-total-metro-and-micro-statistical-areas.html), [Statistics Canada metro estimates](https://www150.statcan.gc.ca/t1/tbl1/en/tv.action?pid=1710014801), [ONS London profile](https://www.ons.gov.uk/visualisations/areas/E12000007) and [Ireland CSO regional estimates](https://www.cso.ie/en/releasesandpublications/ep/p-pme/populationandmigrationestimatesapril2026/keyfindings/).

## First sprint

- [ ] **8A · Prove the look in New York.** Make two skyline candidates and two Yankee Stadium candidates. Compare them with [Boston](../../assets/scenes/boston.png) and [Fenway](../../assets/scenes/fenway.png) inside the real Qt windows. Pick one of each, record the prompt and crops, and use them to test the scene catalog. If the landmark disappears behind the score or glass, change the framing before producing more.
- [ ] **8B · Ship the four skylines.** Finish Los Angeles, Chicago and London with the approved settings. Check every one of the 12 stations, WEEI as a regression case and an unknown custom city. Release this batch independently of venue completion.
- [ ] **8C · Finish five sport views.** Include the approved New York ballpark, one Los Angeles football view, two Chicago arena configurations and one London soccer ground. Review all five together. Keep a sport fallback wherever a scene fails review.
- [ ] **8D · Verify and record.** Commit the fixtures, contact sheet, asset sources, measured package size and performance results. Update the [roadmap](../../ROADMAP.md#artwork-coverage) with the exact shipped coverage and remaining exceptions. Repeat in small commits for subsequent batches.

| Market | Radio art direction | Game scene and recognition test |
| --- | --- | --- |
| New York | Manhattan at sunset across the river, lights reflected in the foreground | [Yankee Stadium](https://www.mlb.com/cut4/30fieldsin30days-yankee-stadium-c201123426) · MLB. Keep its white frieze visible at the rim. Check a Mets game elsewhere never gets this art. |
| Los Angeles | Downtown towers against layered hills and warm haze | [SoFi Stadium](https://www.sofistadium.com/a-z-guide) · NFL. Preserve the canopy and suspended board silhouette. Reuse one football setup for both tenants. |
| Chicago | River bridges and lit towers at blue hour | [United Center](https://www.unitedcenter.com/venue/introduction-history/) · NHL and NBA. Match the bowl, roof and camera, then render separate ice and hardwood views. |
| London | Thames bend and a recognizable bridge in warm dusk light | [Emirates Stadium](https://www.arsenal.com/meetings-and-events/pitch-events) · Premier League. Check the roofline and seating geometry. Other London clubs keep their own venue rules. |

**Keep the queues separate.** After the pilot, ship three or four skylines per batch and review venue art in sets of up to five views. A complicated arena should never delay the next radio cities. Sort venue work by the largest remaining sports markets, including teams outside the radio directory. Use the number of covered teams and followed matchups to break ties. Assign suburban venues to a market for planning and keep their actual location for matching.

## Cover all eight leagues

The picker has 269 entries. Track stations, teams with verified home mappings, distinct venues and approved sport views separately. Multiple teams can share a venue, one venue can host multiple sports, and a team can split home dates. Maintain a row per venue and sport with an owner, reference date, status, aliases, known tenant IDs, source links, image, crop settings and review captures.

| League | Picker entries | First coverage or validation case |
| --- | ---: | --- |
| MLB | 30 | Fenway and Yankee Stadium. Compare both parks in full and compact. Test ESPN and MLB fallback names. |
| NFL | 32 | SoFi with two home teams. Later add the football configuration at Gillette. |
| NHL | 32 | United Center ice, then shared-building checks at [TD Garden](https://www.tdgarden.com/about-td-garden). |
| NBA | 30 | Match the NHL architecture at those arenas and switch to hardwood. |
| Premier League | 20 | Emirates first. Verify which London ground hosts the game. Include Manchester City in the venue queue independently of London radio. |
| MLS | 30 | Include a Toronto soccer view in batch 2. Test a soccer layout at [Gillette](https://www.gillettestadium.com/overview/) separately from football when the feed identifies it. |
| College football | 45 | Use [Boston College’s Alumni Stadium](https://bceagles.com/facilities/alumni-stadium/2) as a campus reference. Test bowl games and ambiguous stadium names. |
| Men’s college basketball | 50 | Test [UConn’s split home schedule](https://uconnhuskies.com/news/2026/9/30/mens-basketball-uconn-announces-mbb-venue-splits-for-2026-27) in Storrs and Hartford. Keep tournaments and unknown opponents on the sport fallback. |

Include fixtures for all eight leagues in the first sprint, even where custom artwork is still queued. Give MLS and both college sports a first visual review in the next venue set. Track college coverage against the pinned picker, since the feed can include more schools.

## Art direction and review

Use the [existing scene prompts](scene-prompts.md) as the style reference and [current rendered screens](sport-scenes.jpg) as the comparison sheet. Version the shared brief. Attach the same approved reference images to each production run. Change only location, verified landmarks, camera and sport configuration. Avoid using the last generated image as the sole reference, which lets the look drift from batch to batch.

> A single full-bleed, photographic 5:4 scene at blue hour. Deep navy shadows, subtle violet midtones, warm coral or amber light, natural materials and believable scale. Level horizon, modest wide angle. Keep the upper center quiet behind the score, frame recognizable detail toward the sides, and let the lower foreground fall into shadow. No UI, readable signs, scores, advertising, logos, watermarks or close faces.

- **Outdoor venues** use an elevated spectator view, authentic field geometry and a restrained sunset. Preserve the architecture that distinguishes the site, even if the composition needs to be asymmetric.
- **Indoor venues** use cool roof light and warm concourse accents. Keep the light source plausible. Match the building between configurations and check goals, baskets, boards, lines and surface proportions.
- **Radio cities** use wider, unobstructed skyline views. Give each city one recognizable silhouette and check that the station artwork and waveform leave it visible. Keep the same time of day for this sprint.
- **Approval** requires two identifiable local features in the master and at least one visible through each main crop. Hide the labels and compare against a same-sport peer. Reject invented landmarks, architecture from another era, impossible sightlines, distracting screen content and washed-out text. Keep source notes and reuse rights alongside the approved prompt. Official links are factual references, not permission to redistribute photos.

## Make the images work in Qt

1. **Catalog.** Replace the Fenway and Boston branches in [Scenes.js](../../ui/Scenes.js) with reviewed, stable keys for cities and venue configurations. Store country and city aliases, provider-specific venue IDs where available, explicit name aliases, sport, resource path, dimensions, full and compact focal points and an optional tint preset. Support accented names, punctuation, sponsor changes and suffixes such as “· Boston, MA”. Never construct paths from feed text.
2. **Resolution.** The current score model primarily exposes venue names. Preserve provider IDs and neutral-site flags when available through normalization, [LiveCatalog](../../ui/LiveCatalog.qml) and spoiler masking. Prefer an exact provider ID plus sport, then an unambiguous normalized alias in context. Use a team only to disambiguate verified candidates. Never guess the building from the home team. Keep a known venue on a partial refresh of the same game, clear it on game change, and honor explicit venue changes or neutral status immediately.
3. **Views.** Following and compact use the featured game’s verified venue or its sport background. Neutral sites and incomplete or conflicting data keep the sport fallback. League browsing and detached scoreboards remain sport-based. Radio and Library use the selected station’s city, with the existing gradient for unknown markets. Keep city and game identity independent when listening to one market during another city’s game. Preserve the original demo scenes.
4. **Rendering.** Move hard-coded aspect ratios, anchors and tints out of [Main.qml](../../ui/Main.qml). Share one crop calculation with [glass cards](../../ui/GlassCard.qml) and their [C++ background samples](../../src/backend.cpp). Load only the current and incoming scenes. Wait for successful decode before fading, cancel stale requests, honor reduced motion and cap the per-thread blur cache. Missing or corrupt files must fall back without a blank frame.
5. **Delivery.** Keep the seven existing scenes available offline. They total about 16.5 MiB. At their mean PNG size another 100 would add roughly 235 MiB. Compare optimized JPEG and WebP against PNG in a packaged build before choosing a format. Test the actual Qt image plugins, original color, sharpness, glass sampling, startup, switching and memory after cycling the catalog. Bundle the pilot locally. Decide on optional offline packs from measured growth before mass production.

## Batch acceptance checklist

- [ ] Render a comparison sheet with the same fixture, logos and UI state for each candidate. Check Following, Radio, Library and compact as applicable at 1400 × 1120, 1120 × 896, 760 × 560, 480 × 320 and 360 × 240, plus 150% scaling. Review long names, high contrast, hidden scores and reduced motion.
- [ ] Extend [scene tests](../../scores/tests/tst_Scenes.qml) for all eight leagues, shared buildings, alternate names, neutral sites, moved games, missing fields, unknown cities and corrupt artwork. Ensure original demo captures remain unchanged.
- [ ] Cycle the scenes repeatedly while playing and recording a local stream. Check for stalls, unbounded memory growth, flashes and mismatched glass. Compare package size and peak memory with the prior batch. Verify offline operation and list native OS checks still pending.
- [ ] Publish only approved images. Commit the updated catalog, reference notes, captures and coverage counts. Leave rejected images out of the bundle and keep the fallback active.
