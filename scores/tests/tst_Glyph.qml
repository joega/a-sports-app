import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Glyph"
    when: windowShown
    visible: true
    width: 100
    height: 100
    property font defaultFont
    readonly property string typeface: defaultFont.family
    readonly property var design: null

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "black"
        Item {
            id: stage
            property real unit: 1
            width: 48
            height: width
            scale: unit
            Ui.Glyph {
                id: icon
                anchors.centerIn: parent
                width: 18
                height: width
                name: "window"
            }
        }
    }

    function init() {
        failOnWarning(/.*/);
        stage.visible = true;
        stage.unit = 1;
        icon.width = 18;
        icon.name = "window";
        icon.ink = "white";
    }

    function test_toolbarResize() {
        let previous = grabImage(backdrop);
        for (const unit of [0.8, 1, 1.5, 2, 1]) {
            stage.unit = unit;
            compare(icon.width, 18);
            compare(icon.extent, Math.round(18 * unit));
            verify(icon.pen * icon.extent / 24 >= 1.4);
            tryVerify(() => !grabImage(backdrop).equals(previous));
            previous = grabImage(backdrop);
        }
    }

    function test_hiddenToolbarRepaints() {
        icon.name = "";
        waitForRendering(backdrop);
        const empty = grabImage(backdrop);
        icon.name = "heart";
        icon.ink = "red";
        stage.unit = 1.5;
        tryVerify(() => !grabImage(backdrop).equals(empty));
        const expected = grabImage(backdrop);

        stage.unit = 1;
        icon.name = "window";
        icon.ink = "white";
        tryVerify(() => !grabImage(backdrop).equals(expected));
        stage.visible = false;
        tryVerify(() => grabImage(backdrop).equals(empty));
        stage.unit = 1.5;
        icon.ink = "red";
        icon.name = "heart";
        waitForRendering(backdrop);
        stage.visible = true;
        tryVerify(() => grabImage(backdrop).equals(expected));
        icon.name = "";
        tryVerify(() => grabImage(backdrop).equals(empty));
    }

    function test_transportUpdates() {
        icon.width = 28;
        icon.name = "play";
        icon.ink = "black";
        waitForRendering(icon);
        const empty = grabImage(backdrop);
        icon.ink = "white";
        tryVerify(() => !grabImage(backdrop).equals(empty));
        const play = grabImage(backdrop);
        icon.name = "pause";
        tryVerify(() => !grabImage(backdrop).equals(play));
        verify(!grabImage(backdrop).equals(empty));
        icon.name = "back";
        waitForRendering(icon);
        const rewind = grabImage(backdrop);
        icon.name = "forward";
        tryVerify(() => !grabImage(backdrop).equals(rewind));
        icon.name = "play";
        tryVerify(() => grabImage(backdrop).equals(play));
    }
}
