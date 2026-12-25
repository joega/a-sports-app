.pragma library

// Only these local resource keys may reach the scene loader. The anchor is
// the fraction of overflow cropped from the top of each window's image.
const scenes = Object.create(null)

function photo(id, tint = "default", compactY = 0, fallback = "neutral", aspect = 1402 / 1122, fullY = 0.22) {
    scenes[id] = {id, aspect, fullY, compactY, tint, fallback}
}

photo("neutral")
// The same skyline serves Radio and several different sports. Its fallback
// depends on the page and the current game, unlike a dedicated venue.
for (const city of ["boston", "manhattan", "chicago", "los-angeles", "london",
                    "dallas", "toronto", "atlanta", "philadelphia",
                    "montreal", "detroit", "seattle", "minneapolis",
                    "san-diego", "denver", "pittsburgh",
                    "columbus", "cleveland", "cincinnati", "dublin", "washington"])
    photo(city, "city", 0, "sport")
// Preserve the waterfront or ridgeline above the transport. In tall players,
// keep the landmark at the near edge instead of cropping both sides equally.
function skyline(id, compactY, compactX, aspect) {
    photo(id, "city", compactY, "sport", aspect)
    scenes[id].compactX = compactX
}
skyline("san-francisco", 0.16, 0.05)
skyline("miami", 0.18, 0.08)
skyline("houston", 0.28, 0.58)
skyline("phoenix", 0.32, 0)
skyline("tampa", 0.18, 0.88)
skyline("salt-lake-city", 0.34, 0.05)
skyline("baltimore", 0.18, 0.08, 1467 / 1072)
skyline("charlotte", 0.20, 0.85)
skyline("kansas-city", 0.18, 0.12)
skyline("milwaukee", 0.17, 0.94)
skyline("st-louis", 0.18, 0.05)
skyline("buffalo", 0.16, 0.09)
skyline("indianapolis", 0.17, 0.08)
skyline("nashville", 0.17, 0.91)
skyline("las-vegas", 0.09, 0.97)
photo("fenway", "fenway", 0, "baseball")
photo("arena", "arena")
photo("baseball", "default", 0.44)
photo("football", "default", 0.44)
photo("basketball", "basketball", 0.44)
photo("soccer", "default", 0.44, "neutral", 1467 / 1072)
photo("yankee", "fenway", 0.12, "baseball")
photo("united-ice", "arena", 1.0, "arena")
photo("united-court", "basketball", 1.0, "basketball")

function get(id) {
    return scenes[id] || scenes.neutral
}

function crop(spec, width, height, compact) {
    const w = Math.max(width, height * Math.max(compact ? 1.58 : 1.25, spec.aspect))
    const h = w / spec.aspect
    const anchorX = compact ? (spec.compactX ?? 0.5) : 0.5
    return Qt.rect((width - w) * anchorX, (height - h) * (compact ? spec.compactY : spec.fullY), w, h)
}
