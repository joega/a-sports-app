// A session bus name can be claimed by any local process. Keep the shared
// tooltip to one bounded line of score text with no markup or bidi overrides.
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
  if (typeof value !== "string" || value.length > 24576 || value.length < 32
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
    if (bytes[offset] || bytes[offset+1] || bytes[offset+2] || !bytes[offset+3] || bytes[offset+3] > 48) return ""
  return "data:image/png;base64," + value
}

function validTeam(t) {
  return !!t && typeof t.id === "string" && /^[a-z0-9.-]+:[a-z0-9-]+$/.test(t.id)
    && typeof t.name === "string" && typeof t.code === "string"
}
function validGame(g) {
  return !!g && typeof g.id === "string" && validTeam(g.a) && validTeam(g.b)
}
function packet(line) {
  if (!line || line.length > 262144) return null
  try {
    const obj = JSON.parse(line)
    const key = Object.keys(obj)[0]
    const value = obj[key]
    if (Object.keys(obj).length !== 1 || !value || typeof value !== "object" || Array.isArray(value)) return null
    if (key === "bar" && value.game && !validGame(value.game)) return null
    if (key === "board" && (!Array.isArray(value.games) || value.games.length > 96 || !value.games.every(validGame)
        || !Array.isArray(value.favorites) || !value.favorites.every(validTeam)
        || !Array.isArray(value.leagues) || !value.leagues.every(l => typeof l.id === "string")
        || !/^\d{8}$/.test(value.today) || (value.date && !/^\d{8}$/.test(value.date)))) return null
    if (key === "report" && value.game && !validGame(value.game)) return null
    if (key === "standings" && value.groups && !value.groups.every(g => g.rows.every(r => validTeam(r.team)))) return null
    if (key === "directory" && value.teams && !value.teams.every(validTeam)) return null
    if (key === "agenda" && value.games && (value.games.length > 128 || !value.games.every(validGame))) return null
    if (key === "preferences" && (!Array.isArray(value.leagues) || !value.options)) return null
    if (["bar", "board", "report", "standings", "marks", "directory", "preferences", "agenda"].includes(key)) return {key, value}
  } catch (_) {}
  return null
}

// Use local noon across DST, matching the app's team and score calendars.
function day(key, offset = 0) {
  if (!key) return new Date()
  return new Date(+key.slice(0,4), +key.slice(4,6)-1, +key.slice(6,8)+offset, 12)
}
function key(date) {
  return date.getFullYear() + ("0"+(date.getMonth()+1)).slice(-2) + ("0"+date.getDate()).slice(-2)
}
function perspective(g, team) {
  const home = team ? team === g.b.id : g.b.favorite && !g.a.favorite
  const scores = (g.masked ? "" : g.score || "").split(" – ")
  const reverse = {W:"L", L:"W"}
  return {first: home ? g.b : g.a, second: home ? g.a : g.b, home,
    score: (home ? scores.reverse() : scores).join(" – "),
    result: g.masked ? "" : home ? reverse[g.result] || "" : g.result || ""}
}
function groups(games) {
  const buckets = {live:[], upcoming:[], hidden:[], completed:[], other:[]}
  for (const g of games) {
    const section = g.masked ? "hidden" : g.stale ? "other" : g.live ? "live" : g.finished ? "completed"
      : g.state === "scheduled" ? "upcoming" : "other"
    buckets[section].push({section, game:g})
  }
  return [].concat(...Object.values(buckets))
}

function search(teams, league, query) {
  const words = query.trim().toLowerCase().split(/\s+/)
  return teams.filter(t => (!league || t.id.startsWith(league+":"))
    && words.every(word => [t.name,t.code,t.id].join(" ").toLowerCase().includes(word)))
}
