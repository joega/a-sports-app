import QtQuick
import QtTest
import "../Scores.js" as Scores
import "../Iconography.js" as Icons

TestCase {
  name: "NativeScores"
  readonly property var a: ({id:"nhl:10",code:"TOR",name:"Toronto Maple Leafs",favorite:false})
  readonly property var b: ({id:"nhl:6",code:"BOS",name:"Boston Bruins",favorite:true})
  readonly property var g: ({a,b,id:"nhl:123",score:"1 – 12",result:"L",finished:true})

  function test_orientation() {
    const home = Scores.perspective(g,"")
    compare(home.first.id,b.id)
    compare(home.score,"12 – 1")
    compare(home.result,"W")
    const away = Scores.perspective(g,a.id)
    compare(away.score,"1 – 12")
    compare(away.result,"L")
    compare(Scores.perspective(Object.assign({},g,{result:"",score:"0 – 0"}),"").result,"")
  }
  function test_masking() {
    const hidden = Object.assign({},g,{masked:true})
    compare(Scores.perspective(hidden,"").score,"")
    compare(Scores.perspective(hidden,"").result,"")
    compare(Scores.groups([hidden])[0].section,"hidden")
  }
  function test_sections() {
    const ordered = Scores.groups([g,{stale:true, live:true},{state:"scheduled"},{live:true}])
    compare(ordered.map(row => row.section),["live","upcoming","completed","other"])
  }
  function test_search() {
    compare(Scores.search([a,b],"nhl"," maple TOR "),[a])
    compare(Scores.search([a,b],"mlb","TOR"),[])
    compare(Scores.search([b,a],"",""),[b,a])
  }
  function test_dates() {
    compare(Scores.key(Scores.day("20280228",1)),"20280229")
    compare(Scores.key(Scores.day("20270101",-1)),"20261231")
    compare(Scores.key(Scores.day("20260307",2)),"20260309")
    compare(Scores.key(Scores.day("20261031",2)),"20261102")
  }
  function test_packets() {
    const board = {today:"20261226",games:[g],favorites:[b],leagues:[{id:"nhl"}]}
    verify(Scores.packet(JSON.stringify({board})))
    for (const raw of ["", "bad", "{}", "[]", '{"bar":[]}', '{"bar":{},"board":{}}',
                       '{"directory":{"teams":[null]}}','{"report":{"game":{}}}',
                       '{"board":{"games":[]}}','{"open":{"action":"refresh"}}'])
      compare(Scores.packet(raw),null)
    board.games = Array(97).fill(g)
    compare(Scores.packet(JSON.stringify({board})),null)
  }
  function test_graphics() {
    compare(Scores.artwork("file:///tmp/untrusted"),"")
    compare(Scores.artwork("https://example.invalid/image.png"),"")
    compare(Scores.artwork("iVBORw0KGgoAAAANSUhEUgAAAgAAAAIA"),"")
    verify(Scores.artwork("iVBORw0KGgoAAAANSUhEUgAAADAAAAAw").startsWith("data:image/png;base64,"))
    compare(Scores.label("team\u202e\n<test>"),"team test")
    compare(Icons.displayText("hockey","Sans"),"H")
    compare(Icons.sportKind("usa.1"),"soccerField")
  }
  function test_player() {
    compare(Scores.playerFor([{dbusName:"org.mpris.MediaPlayer2.Yakker"}]),null)
    const sports = {dbusName:"org.mpris.MediaPlayer2.ASportsApp"}
    compare(Scores.playerFor([{},sports]),sports)
  }
}
