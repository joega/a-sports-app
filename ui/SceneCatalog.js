.pragma library

// Only these local resource keys may reach the scene loader. The anchor is
// the fraction of overflow cropped from the top of each window's image.
const scenes = Object.create(null)

function photo(id, tint = "default", compactY = 0, fallback = "neutral", aspect = 1402 / 1122, fullY = 0.22) {
    scenes[id] = {id, aspect, fullY, compactY, tint, fallback}
}

photo("neutral")
photo("boston", "boston")
photo("fenway", "fenway", 0, "baseball")
photo("arena", "arena")
photo("baseball", "default", 0.44)
photo("football", "default", 0.44)
photo("basketball", "basketball", 0.44)
photo("soccer", "default", 0.44, "neutral", 1467 / 1072)
photo("manhattan", "boston")
photo("yankee", "fenway", 0.12, "baseball")
photo("chicago", "boston")
photo("united-ice", "arena", 0.15, "arena")
photo("united-court", "basketball", 0.15, "basketball")

function get(id) {
    return scenes[id] || scenes.neutral
}
