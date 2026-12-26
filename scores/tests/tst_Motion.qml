import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Motion"
    when: windowShown
    visible: true
    width: 320
    height: 180
    property bool compact: false
    property int visibility: Window.Windowed
    property bool motion: true
    property bool highContrast: false
    property bool demoCapture: false
    property color mint: "#7df4d2"
    readonly property string typeface: action.font.family
    readonly property Ui.Design design: Ui.Design {}
    function accentFill(alpha) {
        return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255);
    }

    Ui.ActionKey {
        id: action
        x: 32
        y: 32
        text: "Listen"
        framed: true
    }
    Ui.NavigationTab {
        id: tab
        x: 170
        y: 32
        text: "Scores"
    }
    readonly property Item wash: action.background.children[0]

    function init() {
        failOnWarning(/.*/);
        motion = false;
        compact = false;
        visibility = Window.Windowed;
        highContrast = false;
        demoCapture = false;
        tab.highlighted = false;
        tab.dot = false;
        action.enabled = true;
        action.visible = true;
        app.forceActiveFocus();
        mouseMove(app, 290, 140);
        compare(wash.opacity, 0);
        motion = true;
    }

    function test_interrupt_data() {
        return ["motion", "contrast", "capture", "disable", "keyboard", "hide"].map(tag => ({tag}));
    }

    function test_interrupt(data) {
        const size = Qt.size(action.width, action.height);
        mouseMove(action, 20, 20);
        verify(action.hovered);
        verify(wash.opacity < 0.10);
        switch (data.tag) {
        case "motion": motion = false; break;
        case "contrast": highContrast = true; break;
        case "capture": demoCapture = true; break;
        case "disable": action.enabled = false; break;
        case "keyboard": action.forceActiveFocus(Qt.TabFocusReason); break;
        case "hide": action.visible = false; break;
        }
        verify(!action.animateFeedback);
        compare(wash.opacity, action.enabled && action.hovered ? 0.10 : 0);
        compare(Qt.size(action.width, action.height), size);
    }

    function test_feedbackLifetime() {
        action.hint = "Listen to the broadcast";
        tryVerify(() => !wash.item);
        mouseMove(action, 12, 16);
        tryVerify(() => !!wash.item);
        const first = wash.item;
        const tip = findChild(first, "controlTip");
        verify(tip && tip.active);
        tryVerify(() => tip.elapsed && tip.item && tip.item.visible);
        compare(tip.item.text, action.hint);
        mouseMove(app, 290, 140);
        verify(!tip.active);
        mouseMove(action, 12, 16);
        compare(wash.item, first);
        verify(tip.active);
        mouseMove(app, 290, 140);
        tryVerify(() => !wash.item && !Qt.isQtObject(first));
        action.hint = Qt.binding(() => action.text);
    }

    function test_tabSelection() {
        const size = Qt.size(tab.width, tab.height);
        tab.highlighted = true;
        compare(tab.ink, mint);
        verify(tab.background.border.width > 0);
        compare(tab.background.border.color, design.selectedStroke);
        verify(tab.fill.a < design.selected.a);
        motion = false;
        compare(tab.fill, design.selected);
        tab.highlighted = false;
        compare(tab.background.border.width, 0);
        compare(tab.fill.a, 0);
        motion = true;
        tab.highlighted = true;
        tryCompare(tab, "fill", design.selected);
        tab.highlighted = false;
        highContrast = true;
        compare(tab.fill.a, 0);
        tab.highlighted = true;
        compare(tab.fill, design.selected);
        compare(Qt.size(tab.width, tab.height), size);
    }

    function test_recordingTab() {
        const width = tab.implicitWidth;
        const label = tab.contentItem;
        tab.dot = true;
        verify(tab.leftPadding > 0);
        compare(tab.implicitWidth, width + tab.leftPadding);
        verify(!label.truncated);
        compare(tab.Accessible.name, "Scores");
        tab.dot = false;
        compare(tab.implicitWidth, width);
        compare(tab.leftPadding, 0);
    }

    function test_compactContrast() {
        compact = true;
        tab.highlighted = true;
        compare(tab.background.border.width, 0);
        highContrast = true;
        verify(tab.background.border.width > 0);
        compare(tab.fill, design.selected);
    }

    function test_minimizeDuringSelection() {
        tab.highlighted = true;
        verify(tab.animateFeedback);
        visibility = Window.Minimized;
        verify(!tab.animateFeedback);
        compare(tab.fill, design.selected);
        tab.highlighted = false;
        compare(tab.fill.a, 0);
    }

    function test_favoritePress() {
        action.glyph = "outline";
        const icon = action.contentItem.children[0].children[0];
        const size = Qt.size(action.width, action.height);
        mousePress(action, 20, 20);
        verify(icon.scale < 1);
        action.glyph = "heart";
        compare(Qt.size(action.width, action.height), size);
        motion = false;
        compare(icon.scale, 1);
        mouseRelease(action, 20, 20);
        action.glyph = "";
    }

    function test_pressAndRelease() {
        mouseMove(action, 20, 20);
        mousePress(action, 20, 20);
        compare(wash.opacity, 0.22);
        mouseRelease(action, 20, 20);
        tryCompare(wash, "opacity", 0.10);
        mouseMove(app, 290, 140);
        tryCompare(wash, "opacity", 0);
    }
}
