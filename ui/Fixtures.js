.pragma library
const stations = [
    {name:"WEEI 93.7", call:"WEEI-FM", city:"Boston, MA", art:"weei-fm.png"},
    {name:"98.5 The Sports Hub", call:"WBZ-FM", city:"Boston, MA", art:"sports-hub.png"},
    {name:"104.3 The Score", call:"WSCR", city:"Chicago, IL", art:"wscr.webp"},
    {name:"92.9 The Game", call:"WZGC-FM", city:"Atlanta, GA", art:"wzgc-fm.webp"}
]
const teams = {
    bos:["Boston Red Sox","BOS",54,38], nyy:["New York Yankees","NYY",52,40],
    chc:["Chicago Cubs","CHC",49,42], stl:["St. Louis Cardinals","STL",45,47],
    sd:["San Diego Padres","SD",51,40], lad:["Los Angeles Dodgers","LAD",59,33],
    bru:["Boston Bruins","BOS",31,19], tor:["Toronto Maple Leafs","TOR",29,21],
    cel:["Boston Celtics","BOS",35,14], det:["Detroit Pistons","DET",28,21],
    ne:["New England Patriots","NE",10,5], buf:["Buffalo Bills","BUF",11,4]
}
const games = [
    {league:"MLB", a:"bos", b:"nyy", score:"4 – 3", state:"Bot 7th", detail:"Bottom 7th   ·   1 out", venue:"Fenway Park   ·   Boston, MA"},
    {league:"MLB", a:"chc", b:"stl", time:"8:15 PM",venue:"Wrigley Field   ·   Chicago, IL"},
    {league:"MLB", a:"sd", b:"lad", time:"10:10 PM",venue:"Petco Park   ·   San Diego, CA"},
    {league:"NHL", a:"bru", b:"tor",score:"3 – 2",state:"3rd  08:42",detail:"3rd period   ·   08:42",venue:"TD Garden   ·   Boston, MA"},
    {league:"NBA", a:"cel", b:"det",time:"7:30 PM",venue:"TD Garden   ·   Boston, MA"},
    {league:"NFL", a:"ne", b:"buf",time:"Sun 1:00 PM",venue:"Gillette Stadium   ·   Foxborough, MA"}
]
