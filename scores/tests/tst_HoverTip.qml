import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: test
    name: "HoverTip"
    when: windowShown
    visible: true
    width: 480
    height: 260

    Component {
        id: button
        Item {
            x: 100
            y: 120
            width: 120
            height: 48
            property alias tip: popup
            Ui.HoverTip {
                id: popup
                label: "Listen to the broadcast"
                delay: 25
            }
        }
    }

    function test_ownerRemoved_data() {
        return [{tag: "pending", shown: false}, {tag: "visible", shown: true}];
    }

    function test_ownerRemoved(data) {
        failOnWarning(/ToolTip.qml|HoverTip.qml|Cannot read property/);
        const owner = createTemporaryObject(button, test);
        verify(owner);
        verify(!owner.tip.item);
        owner.tip.active = true;
        const pending = owner.tip.item;
        verify(pending.running);
        if (data.shown)
            tryCompare(owner.tip, "elapsed", true);
        const popup = owner.tip.item;
        verify(popup);
        if (data.shown) {
            compare(popup.parent, owner);
            tryCompare(popup, "visible", true);
            compare(popup.text, "Listen to the broadcast");
        }
        owner.destroy();
        tryVerify(() => !Qt.isQtObject(owner));
        tryVerify(() => !Qt.isQtObject(popup));
        wait(50);
    }

    function test_cancelAndWrap() {
        failOnWarning(/.*/);
        const owner = createTemporaryObject(button, test);
        owner.tip.active = true;
        owner.tip.active = false;
        wait(50);
        verify(!owner.tip.item && !owner.tip.elapsed);
        owner.tip.label = "<b>Audio & TV</b> " + "LongName".repeat(18);
        owner.tip.active = true;
        tryCompare(owner.tip, "elapsed", true);
        const popup = owner.tip.item;
        tryCompare(popup, "visible", true);
        compare(popup.contentItem.textFormat, Text.PlainText);
        verify(popup.width <= 360);
        tryVerify(() => popup.contentItem.lineCount > 1);
        owner.tip.label = "Another station";
        verify(!owner.tip.elapsed);
        owner.tip.active = false;
        verify(!owner.tip.item);
    }
}
