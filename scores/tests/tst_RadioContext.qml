import QtQuick
import QtTest
import "../../ui/RadioContext.js" as Context

TestCase {
    name: "RadioContext"
    function test_uniqueListing() {
        const result = {feeds:[{station:"a", reason:"Game listing"}], shared:[], conflicts:[]};
        const game = {id:"nhl:1", live:true};
        const resolve = () => result;
        compare(Context.listed([game],"a",resolve),game);
        compare(Context.listed([game],"b",resolve),null);
        compare(Context.listed([game, {id:"nhl:2",live:true}],"a",resolve),null);
        for (const patch of [{masked:true},{live:false},{stale:true},{state:"Partial"}])
            compare(Context.listed([Object.assign({},game,patch)],"a",resolve),null);
        for (const key of ["conflicts","shared"]) {
            result[key] = ["a"];
            compare(Context.listed([game],"a",resolve),null);
            result[key] = [];
        }
        for (const reason of ["Team radio","Saved for this game","Saved team station"]) {
            result.feeds[0].reason = reason;
            compare(Context.listed([game],"a",resolve),null);
        }
    }
}
