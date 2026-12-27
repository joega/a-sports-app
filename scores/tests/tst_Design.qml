import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Design"
    when: windowShown
    visible: true
    width: 500
    height: 240
    property color mint: "#7df4d2"
    property bool motion: false
    property bool highContrast: false
    property string typeface: Qt.application.font.family
    readonly property Ui.Design design: Ui.Design {}
    readonly property bool liveMode: false
    readonly property var session: QtObject {
        readonly property bool ready: true
        property bool playing: false
        readonly property QtObject player: QtObject {
            property bool hasSession: false
            function togglePlayback() { app.session.playing = !app.session.playing; }
        }
        property real volume: 0.5
        function setVolume(value) { volume = value; }
    }
    readonly property var dvr: ({previewing: false, pending: ""})
    function accentFill(alpha) {
        return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255);
    }

    Component {
        id: leagueBadge
        Ui.LeagueBadge { league: "NCAAM"; onField: false }
    }
    function test_leagueBadge() {
        const badge = createTemporaryObject(leagueBadge, app);
        verify(badge);
        for (const name of ["NCAAM", "NCAAF", "WNBA", "MLS"]) {
            badge.league = name;
            tryCompare(badge, "truncated", false, 1000, name);
        }
        const neutral = badge.color;
        badge.onField = true;
        compare(badge.color, design.selected);
        badge.onField = false;
        compare(badge.color, neutral);
        app.highContrast = true;
        compare(badge.color, design.field);
        app.highContrast = false;
    }

    Ui.ActionKey {
        id: action
        x: 10
        y: 10
        width: 148
        text: "Station details"
        px: 18
        glyph: "pulse"
        framed: true
    }
    Ui.VolumeSlider {
        id: slider
        x: 190
        y: 10
        width: 155
        height: 36
    }
    Component {
        id: transport
        Ui.TransportRow {
            y: 95
            playSize: 74
            skipSize: 28
        }
    }
    function init() {
        failOnWarning(/.*/);
        action.enabled = true;
        action.highlighted = false;
        app.highContrast = false;
        app.motion = false;
        app.mint = "#7df4d2";
    }
    Component {
        id: label
        Ui.LabelText { text: "11:11" }
    }
    function test_typefaceChange() {
        const first = createTemporaryObject(label, app);
        const second = createTemporaryObject(label, app);
        const original = app.typeface;
        try {
            first.bold = true;
            compare(second.font.weight, Font.Normal);
            // Generic family aliases trigger a slow missing-font warning on macOS.
            const alternate = Qt.fontFamilies().find(name => name !== original && !name.startsWith("."));
            verify(!!alternate, "The typeface cache test needs a second installed font");
            app.typeface = alternate;
            compare(first.font.family, app.typeface);
            compare(second.font.family, app.typeface);
            compare(first.font.weight, Font.DemiBold);
            compare(second.font.weight, Font.Normal);
        } finally {
            app.typeface = original;
        }
    }
    function test_typography() {
        const clock = createTemporaryObject(label, app);
        verify(clock);
        compare(clock.font.family, app.typeface);
        compare(clock.font.pixelSize, design.section);
        compare(clock.font.weight, Font.Normal);
        if (Qt.application.font.features !== undefined)
            compare(clock.font.features.tnum, 1);
        clock.bold = true;
        compare(clock.font.weight, Font.DemiBold);
        clock.prominent = true;
        compare(clock.font.weight, Font.Bold);
        clock.px = design.featuredScore;
        compare(clock.font.pixelSize, design.featuredScore);
        clock.text = "88:88";
        if (Qt.application.font.features !== undefined)
            compare(clock.font.features.tnum, 1);
    }
    Component { id: primary; Ui.ActionKey { text: "Record"; glyph: "plus"; fill: app.mint; ink: app.design.ink; framed: true } }
    function test_controlHierarchy() {
        const key = createTemporaryObject(primary, app);
        verify(key);
        compare(key.implicitHeight, design.controlHeight);
        compare(key.px, design.lead);
        compare(key.iconSize, design.lead);
        verify(key.emphatic);
        compare(key.background.border.width, 0);
        key.text = "";
        compare(key.iconSize, design.controlIcon);
        key.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(key, "visualFocus", true);
        verify(key.background.border.width > 0);
        verify(key.background.border.color !== key.fill);
    }
    function test_framedControl_data() {
        return [0.75, 0.8, 1, 1.25, 1.5, 2].map(scale => ({tag: String(scale), scale}));
    }
    function test_framedControl(data) {
        const key = createTemporaryObject(primary, app, {
            fill: design.surface, ink: design.text, scale: data.scale
        });
        verify(key);
        verify(key.outlined);
        verify(key.background.antialiasing);
        verify(!key.background.border.pixelAligned);
        const stroke = key.background.border.width;
        verify(stroke * data.scale >= 1);
        const row = key.contentItem.children[0];
        tryVerify(() => row.width > 0);
        verify(Math.abs(row.x + row.width / 2 - key.contentItem.width / 2) <= 0.5);
        verify(Math.abs(row.y + row.height / 2 - key.contentItem.height / 2) <= 0.5);
        verify(row.x >= design.inset);
        verify(row.x + row.width <= key.contentItem.width - design.inset);
        verify(row.y >= design.gap && row.y + row.height <= key.contentItem.height - design.gap);
        const icon = row.children[0];
        const caption = row.children[2];
        verify(!caption.truncated && caption.paintedWidth <= caption.width + 1);
        verify(icon.x + icon.width + design.gap <= caption.x);
        const bounds = Qt.rect(row.x, row.y, row.width, row.height);
        key.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(() => key.background.border.width > stroke);
        compare(Qt.rect(row.x, row.y, row.width, row.height), bounds);
    }
    // Relative luminance in linear sRGB. Measure the enabled foreground
    // against the control composited over the dialog, including translucent fills.
    function luminance(color) {
        function linear(c) {
            return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        }
        return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
    }
    function test_contrast() {
        const key = createTemporaryObject(primary, app);
        verify(key);
        for (const high of [false, true]) {
            app.highContrast = high;
            for (const highlighted of [false, true]) {
                action.highlighted = highlighted;
                for (const control of [key, action]) {
                    const surface = Qt.tint(design.dialog, control.background.color);
                    const caption = control.contentItem.children[0].children[2];
                    const foreground = Qt.tint(surface, caption.color);
                    const a = luminance(surface) + 0.05;
                    const b = luminance(foreground) + 0.05;
                    const ratio = Math.max(a, b) / Math.min(a, b);
                    verify(ratio >= 4.5, control.text + " contrast " + ratio);
                }
            }
        }
    }
    function test_highContrastOverBrightSky() {
        const normal = design.photoLabelShade.a;
        app.highContrast = true;
        verify(design.photoLabelShade.a > normal);
        for (const shade of [design.photoLabelShade, design.photoActionShade]) {
            const sky = Qt.tint("white", shade);
            for (const ink of [design.text, design.muted, app.mint])
                verify((luminance(ink) + 0.05) / (luminance(sky) + 0.05) >= 4.5);
        }
    }
    function test_palette() {
        const normalStroke = design.stroke.a;
        const selected = design.selected.toString();
        action.highlighted = true;
        compare(action.fill.toString(), selected);
        app.mint = "#ffe484";
        compare(action.ink, app.mint);
        verify(action.fill.toString() !== selected);
        app.highContrast = true;
        verify(design.stroke.a > normalStroke);
        compare(design.muted, design.text);
        compare(design.hoverMs, 0);
        app.motion = true;
        verify(design.hoverMs > 0);
    }
    function test_feedback() {
        const width = action.implicitWidth;
        action.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(action, "visualFocus", true);
        compare(action.background.border.color, app.mint);
        mouseMove(action, 20, 20);
        tryCompare(action, "hovered", true);
        const wash = action.background.children[0];
        const hover = wash.opacity;
        verify(hover > 0);
        mousePress(action, 20, 20);
        verify(wash.opacity > hover);
        mouseRelease(action, 20, 20);
        compare(wash.opacity, hover);
        action.enabled = false;
        compare(wash.opacity, 0);
        verify(action.opacity < 1);
        compare(action.implicitWidth, width);
    }
    function test_volume() {
        slider.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(slider, "visualFocus", true);
        compare(slider.handle.color, app.mint);
        for (const expansion of [0, 0.5, 1]) {
            slider.expansion = expansion;
            compare(slider.handle.width, 12 + 7 * expansion);
            compare(slider.background.height, 3 + 2 * expansion);
            const width = slider.handle.width;
            mousePress(slider, 32, 18);
            mouseMove(slider, slider.width - 1, 18);
            compare(slider.handle.width, width);
            mouseRelease(slider, slider.width - 1, 18);
            compare(session.volume, 1);
            keyClick(Qt.Key_Left);
            verify(session.volume < 1);
        }
    }
    function test_transportPressKeepsTarget() {
        const row = createTemporaryObject(transport, app);
        const play = findChild(row, "play");
        const mark = play.contentItem.children[0];
        const target = Qt.rect(play.x, play.y, play.width, play.height);
        app.motion = true;
        mousePress(play, play.width / 2, play.height / 2);
        verify(mark.scale < 1);
        compare(Qt.rect(play.x, play.y, play.width, play.height), target);
        app.motion = false;
        compare(mark.scale, 1);
        mouseRelease(play, play.width / 2, play.height / 2);
        verify(session.playing);
        session.playing = false;
        verify(!play.down);
    }
    function test_transport() {
        const row = createTemporaryObject(transport, app);
        verify(row);
        row.stations = true;
        const keys = ["previousStation", "rewind", "play", "forward", "nextStation"]
            .map(name => findChild(row, name));
        tryVerify(() => keys.every((key, i) => key && key.visible
            && key.x >= (i ? keys[i - 1].x + keys[i - 1].width : 0)
            && key.x + key.width <= row.width && key.y >= 0 && key.y + key.height <= row.height));
        const play = findChild(row, "play");
        verify(play);
        compare(play.hint, "Play");
        app.session.player.hasSession = true;
        compare(play.hint, "Resume");
        app.session.playing = true;
        compare(play.hint, "Pause");
        app.session.playing = false;
        app.session.player.hasSession = false;
        compare(play.iconSize, 37);
        play.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(play, "visualFocus", true);
        verify(play.background.border.color !== play.fill);
        row.playSize = 58;
        compare(play.iconSize, 29);
        compare(play.width, 58);
    }
}
