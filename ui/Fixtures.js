.pragma library

// Keys remain stable when the catalog is re-sorted or filtered.
const stations = {
    "weei-fm": {name: "WEEI 93.7", shortName: "WEEI", call: "WEEI-FM", city: "Boston, MA", art: "weei-fm.png", dark: true},
    "wbz-fm": {name: "98.5 The Sports Hub", shortName: "98.5", call: "WBZ-FM", city: "Boston, MA", art: "sports-hub.png", inset: true},
    "wscr": {name: "104.3 The Score", call: "WSCR", city: "Chicago, IL", art: "wscr.webp"},
    "wzgc-fm": {name: "92.9 The Game", call: "WZGC-FM", city: "Atlanta, GA", art: "wzgc-fm.webp"}
}

const teams = {
    bos: {name: "Boston Red Sox", code: "BOS", wins: 54, losses: 38},
    nyy: {name: "New York Yankees", code: "NYY", wins: 52, losses: 40},
    chc: {name: "Chicago Cubs", code: "CHC", wins: 49, losses: 42},
    stl: {name: "St. Louis Cardinals", code: "STL", wins: 45, losses: 47},
    sd:  {name: "San Diego Padres", code: "SD", wins: 51, losses: 40},
    lad: {name: "Los Angeles Dodgers", code: "LAD", wins: 59, losses: 33},
    bru: {name: "Boston Bruins", code: "BOS", wins: 31, losses: 19},
    tor: {name: "Toronto Maple Leafs", code: "TOR", wins: 29, losses: 21},
    cel: {name: "Boston Celtics", code: "BOS", wins: 35, losses: 14},
    det: {name: "Detroit Pistons", code: "DET", wins: 28, losses: 21},
    ne:  {name: "New England Patriots", code: "NE", wins: 10, losses: 5},
    buf: {name: "Buffalo Bills", code: "BUF", wins: 11, losses: 4}
}

const games = {
    "mlb-bos-nyy": {league: "MLB", a: "bos", b: "nyy", score: "4 – 3", state: "Bot 7th", detail: "Bottom 7th   ·   1 out", venue: "Fenway Park   ·   Boston, MA", scene: "fenway"},
    "mlb-chc-stl": {league: "MLB", a: "chc", b: "stl", time: "8:15 PM", venue: "Wrigley Field   ·   Chicago, IL"},
    "mlb-sd-lad": {league: "MLB", a: "sd", b: "lad", time: "10:10 PM", venue: "Petco Park   ·   San Diego, CA"},
    "nhl-bru-tor": {league: "NHL", a: "bru", b: "tor", score: "3 – 2", state: "3rd  08:42", detail: "3rd period   ·   08:42", venue: "TD Garden   ·   Boston, MA", scene: "arena"},
    "nba-cel-det": {league: "NBA", a: "cel", b: "det", time: "7:30 PM", venue: "TD Garden   ·   Boston, MA"},
    "nfl-ne-buf": {league: "NFL", a: "ne", b: "buf", time: "Sun 1:00 PM", venue: "Gillette Stadium   ·   Foxborough, MA"}
}
