# Artwork

Twenty-eight AI-generated scenes cover [19 skylines](../docs/artwork/station-skylines.jpg), two ballparks, two United
Center configurations and five sport backgrounds. See the [New York and Chicago
prompts and reference images](../docs/artwork/phase8-prompts.md), the
[Los Angeles and London review](../docs/artwork/phase8b-prompts.md), the
[second skyline batch](../docs/artwork/batch2-prompts.md), the
[third skyline batch](../docs/artwork/batch3-prompts.md), the
[fourth skyline batch](../docs/artwork/batch4-prompts.md), the
[fifth skyline batch](../docs/artwork/batch5-prompts.md) and the
[generic venue prompts](../docs/artwork/scene-prompts.md). Qt draws
the interface and team marks separately. City and venue artwork can take
priority over the generic scenes without changing team identities.

[Build-time packing](../cmake/Artwork.cmake) leaves these sources intact.
The default uses quality 94 JPEG at original size for 25 scenes and keeps
the Boston, Fenway and generic hockey PNGs for exact demo reproduction.
The [Qt encoder](../tools/pack-artwork.cpp) uses lossless WebP for raster
team logos only when it saves space and preserves every premultiplied pixel.
The two SVG marks and station artwork pass through unchanged. See the
[packaging measurements](../docs/artwork/phase8d.md) for details.

Team and station trademarks and artwork belong to their respective owners.
These identification assets are excluded from the code license. This private
visual study is unaffiliated with the teams, leagues or broadcasters. Review
rights and replace assets if needed before public distribution.

- Boston hanging socks from [Wikimedia](https://upload.wikimedia.org/wikipedia/en/6/6d/RedSoxPrimary_HangingSocks.svg)
- Yankees from [MLB](https://www.mlbstatic.com/team-logos/147.svg)
- Original Cubs, Cardinals, Padres and Dodgers marks from ESPN's MLB 500-dark CDN.
- The original NHL set and the Boston and Detroit NBA and New England and Buffalo NFL marks came from locally cached scoreboard artwork.
- The [source list](../docs/artwork/team-sources.tsv) records 914 additional team images. Of these, 37 came from Sportray’s read-only logo cache and 877 from ESPN’s CDN. The cache uses the SHA-256 of the full URL plus `.img`. Match by provider ID and sport. Codes like CHI can identify several teams.
- The same school artwork serves college football and men's basketball. The ESPN snapshot supplied 782 distinct school marks, including all 365 men's basketball teams and 681 football programs. Another 82 football records had no published mark in the snapshot. Missing marks use the team abbreviation. No logo downloads occur at runtime.
- All 37 radio marks come from [Yakker’s artwork collection](stations/SOURCES.md) at revision `d1449db`. The same revision supplies the bundled station directory. Custom streams use the app mark and never download logos.
