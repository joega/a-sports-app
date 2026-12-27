// A session bus name can be claimed by any local process. Keep the shared
// tooltip to one bounded line of station text with no markup or bidi overrides.
function label(value) {
  return (typeof value === "string" ? value : "").slice(0, 64)
    .replace(/[<>\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/g, " ")
    .replace(/\s+/g, " ").trim()
}

function playerFor(players) {
  return players.find(p => p?.dbusName === "org.mpris.MediaPlayer2.ASportsApp") || null
}

function artwork(value) {
  // Only a small PNG thumbnail from the app can become an Image source.
  if (typeof value !== "string" || value.length > 131072 || value.length < 32
      || !value.startsWith("iVBORw0KGgoAAAANSUhEU") || /[^A-Za-z0-9+/=]/.test(value)) return ""
  // Check IHDR before a decoder can allocate the advertised dimensions.
  // The first 32 Base64 characters cover the first 24 bytes exactly.
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  const bytes = []
  for (let i = 0; i < 32; i += 4) {
    let group = 0
    for (let j = 0; j < 4; ++j) {
      const n = alphabet.indexOf(value[i + j])
      if (n < 0) return ""
      group = group * 64 + n
    }
    bytes.push(group >> 16, (group >> 8) & 255, group & 255)
  }
  for (const offset of [16, 20])
    if (bytes[offset] || bytes[offset+1] || bytes[offset+2] || !bytes[offset+3] || bytes[offset+3] > 144) return ""
  return "data:image/png;base64," + value
}

function packet(line) {
  if (!line || line.length > 262144) return null
  try {
    const obj = JSON.parse(line)
    const key = Object.keys(obj)[0]
    const value = obj[key]
    if (Object.keys(obj).length !== 1 || !value || typeof value !== "object" || Array.isArray(value)) return null
    if (key === "bar" && (!Number.isInteger(value.active) || value.active < 0 || value.active > 10000)) return null
    if (key === "detail" && (!Number.isFinite(value.sleep) || value.sleep < 0
        || value.sleep > 8640000000000000 || !Number.isFinite(value.speed))) return null
    if (key === "time" && ![value.cursor, value.end, value.delay].every(Number.isFinite)) return null
    if (key === "directory" && !validRows(value.rows, 512)) return null
    if (key === "library" && !["recordings", "clips", "schedules"].every(k => validRows(value[k], 50))) return null
    if (["bar", "detail", "time", "directory", "library"].includes(key)) return {key, value}
  } catch (_) {}
  return null
}

function validRows(rows, limit) {
  return Array.isArray(rows) && rows.length <= limit && rows.every(r => r && typeof r.id === "string"
    && r.id.length > 0 && r.id.length <= 128 && !/[\x00-\x1f]/.test(r.id))
}

function stations(rows, query) {
  const words = query.trim().toLowerCase().split(/\s+/)
  return rows.filter(r => {
    const text = [r.name, r.call, r.city].map(label).join(" ").toLowerCase()
    return words.every(w => text.includes(w))
  }).sort((a, b) => (a.preset >= 0 ? a.preset : Infinity) - (b.preset >= 0 ? b.preset : Infinity))
}

function status(value, player) {
  if (["idle", "playing", "paused", "connecting", "interrupted", "recovering", "buffering", "error"].includes(value))
    return value
  return player?.isPlaying ? "playing" : player?.canPause ? "paused" : "idle"
}
