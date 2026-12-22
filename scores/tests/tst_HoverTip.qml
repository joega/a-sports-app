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
        const popup = owner.tip.item;
        verify(popup);
        compare(popup.parent, owner);
        if (data.shown) {
            tryCompare(popup, "visible", true);
            compare(popup.text, "Listen to the broadcast");
        }
        owner.destroy();
        tryVerify(() => !Qt.isQtObject(owner));
        tryVerify(() => !Qt.isQtObject(popup));
        wait(50);
    }
}
