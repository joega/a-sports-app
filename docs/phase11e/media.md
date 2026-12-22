# Media and data distribution review

**Hold public release of the current media set.** The repository traces the 993 team and station marks to sources and explicitly excludes them from the [MIT code license](../../LICENSE). It records no public redistribution clearance for those marks. The unresolved questions below concern evidence for this use. An open item does not establish a prohibition.

## What the candidate contains

Reviewed December 21, 2026 against source revision `2dbff36`, the Linux candidate’s generated Qt resource lists and their input files, and the staged Linux audio helper. The [resource rules](../../CMakeLists.txt) include the whole assets tree. [Packing](../../cmake/Artwork.cmake) changes the representation of the images. Hiding an image in the UI still leaves it in the executable.

| Material | Evidence | Release work |
| --- | --- | --- |
| 956 team marks | The [source table](../artwork/team-sources.tsv) maps 877 ESPN CDN and 37 Sportray cache files. The [artwork notes](../../assets/README.md) cover the other 42, including two SVGs from Wikimedia and MLB, four ESPN baseball marks and 36 cached hockey, basketball and football images. All 954 raster marks packed as WebP in this build. | Trace the older cache entries to originals. Record an approved basis for reproducing and displaying each set, including transformations and use in screenshots. Otherwise remove the files from resources and test [abbreviation badges](../../ui/TeamMark.qml). |
| 37 station marks | All 27 PNG and 10 WebP filenames match the [station directory](../../audio/stations.json) and [source notes](../../assets/stations/SOURCES.md). Yakker revision `d1449db` collected these from stations, players and brand kits. | Review broadcaster identification and brand conditions separately from the directory license. For unapproved marks, omit the files and clear both live and demo references so [the app icon](../../ui/Artwork.qml) appears. |
| 28 generated backgrounds | The [artwork index](../../assets/README.md) links generation notes for 19 skylines, four named venue views and five generic sports scenes. The build retains Boston, Fenway and arena PNGs and encodes 25 JPEGs. [Early references](../artwork/phase8-prompts.md) include those three originals. | Retain generation and input records, especially for the three seed images. Confirm the terms applicable when created and inspect final crops for unintended brands or signage. Replace any unresolved scene. |
| App identity and fonts | The [SVG](../../share/a-sports-app.svg) supplies the [native icon renders](../../share/generate-icons.py). [Glyphs](../../ui/Glyph.qml) use Qt Canvas. [Main.qml](../../ui/Main.qml) selects Segoe UI, the application font or Adwaita Sans. No font files appeared in the application resource lists or Linux staging tree. | Confirm authorship of the app mark. Check native kits for additional font or image files before signing. |
| Preview audio | The [audio notes](../../audio/README.md) describe an original synthesized 64-second instrumental. The staged helper contains the exact bytes of [ballpark.mp3](../../audio/ballpark.mp3) and the station JSON. Neither synthetic test tone file appeared verbatim. | Retain the contributor’s record for the composition and recording. Exclude user captures, clips and profiles from all examples and release archives. |

## Catalogs, services and source releases

- **Radio.** Qt and the [Go helper](../../audio/stations.go) both embed 24 sports and 13 news entries from [Yakker](../../audio/licenses/yakker.txt). Their URLs identify streams on 15 initial hosts. The stations supply programming at runtime. Review directory inclusion, direct playback, territory restrictions, rewind, recording, clip export and speaker relay with each provider. Keep unavailable services out of both catalogs and matching rules. A successful tune establishes connectivity only.
- **Scores and listings.** The [score service](../../scores/README.md) includes a 269-team catalog adapted from Sportray. The app also embeds [demo data](../../ui/Fixtures.js), [team associations](../radio-coverage.md) and [72 NHL schedule entries plus three preview assignments](../phase11b/evidence.md#reviewed-nhl-schedules). Check reuse of the snapshots separately from live NHL, ESPN and MLB access, display, caching, attribution and request limits. Remove unresolved snapshots or disable affected integrations before release.
- **Source and publicity.** The [score test target](../../scores/CMakeLists.txt) alone carries 77 JSON fixtures. Review those responses, documentation screenshots, comparison sheets and the original artwork tree before publishing source or promotional material. A stripped binary leaves those copies untouched.

For each retained set, store the reviewer, date, exact files or hashes, source, permitted uses, territories, expiry and required attribution with the release record. Include applicable credits in the shipped notices. Check that readers can access them offline. The artwork README links into the repository, and the team source table is outside the application resources. Rebuild and recheck each platform after removals, including offline demo, live station selection, saved playback and fallback badges.

## Repeat the inventory

Run from the repository root after compiling a clean candidate. Substitute its CMake build directory as needed.

```sh
python3 tools/media-review/inventory.py build/11e-candidate > build/media-inputs.tsv
```

The [offline check](../../tools/media-review/inventory.py) compares Qt asset aliases with the source tree, checks team source coverage and station artwork references, and emits SHA-256 hashes of the Qt inputs and sample audio. Compare the output with the reviewed release record. It does not inspect the finished archive, verify source URLs or determine permissions. Inspect the final package separately for runtime additions and notice files.
