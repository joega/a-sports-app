import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: editor
    panelWidth: 980
    panelHeight: 830
    title: cut.kind === "live" ? "Clip live history" : "Clip a recording"
    readonly property var dvr: app.dvr
    readonly property var cut: dvr.cut
    readonly property int fromMs: Math.round(range.first.value)
    readonly property int toMs: Math.round(range.second.value)
    readonly property int offset: Math.round(cut.sourceStart * 1000)
    readonly property bool valid: fromMs < toMs && toMs <= cut.durationMs
    readonly property bool previewing: dvr.previewing
    readonly property string sourceName: dvr.title({label: cut.sourceTitle, id: cut.id})
    readonly property string stamp: Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss-zzz")
    readonly property string problem: !valid ? "Choose an end after the start."
        : !clipTitle.text.trim() ? "Enter a title."
        : !/\.opus$/i.test(path.text.trim()) ? "Enter a new filename ending in .opus." : ""
    property bool exporting: false

    function timeLabel(ms) {
        const seconds = Math.floor(ms / 1000);
        const hours = Math.floor(seconds / 3600);
        const minutes = Math.floor(seconds / 60) % 60;
        return (hours ? hours + ":" : "") + String(minutes).padStart(2, "0") + ":"
            + String(seconds % 60).padStart(2, "0") + "." + String(ms % 1000).padStart(3, "0");
    }
    function save() {
        if (exporting || dvr.busy || problem)
            return;
        exporting = true;
        if (!dvr.send("export", {fromMs, toMs, title: clipTitle.text.trim(), path: path.text.trim()}))
            exporting = false;
    }
    Connections {
        target: editor.dvr
        function onCompleted(action, success) {
            if (action !== "export" || !editor.exporting)
                return;
            editor.exporting = false;
            if (success)
                editor.dvr.showLibrary("Clips");
        }
        function onPathChosen(purpose, pathName) {
            if (purpose === "export" && pathName)
                path.text = pathName;
        }
    }
    component Grip: Rectangle {
        required property var handle
        width: 20
        height: range.height
        y: 0
        x: range.leftPadding + handle.visualPosition * (range.availableWidth - width)
        radius: 7
        color: handle.pressed ? "white" : app.mint
        border.width: activeFocus ? 3 : 0
        border.color: "white"
        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Right && event.key !== Qt.Key_Left)
                return;
            const step = event.modifiers & Qt.ShiftModifier ? 1000 : 100;
            handle.value += event.key === Qt.Key_Right ? step : -step;
            event.accepted = true;
        }
        Rectangle { anchors.centerIn: parent; width: 3; height: 35; radius: 2; color: "#11243a" }
    }
    Column {
        width: parent.width
        spacing: 16
        LabelText {
            width: parent.width
            px: 25
            bold: true
            text: editor.sourceName
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            px: 19
            color: "#c4d5e2"
            text: (editor.cut.kind === "live" ? "This selection is fixed as live audio continues." : "The waveform includes up to 30 seconds before the playback position.")
                + " Drag a handle or use Tab and the arrow keys. Hold Shift to move by one second."
        }
        RangeSlider {
            id: range
            objectName: "clipRange"
            width: parent.width
            height: 128
            padding: 0
            from: 0
            to: editor.cut.durationMs
            stepSize: 1
            snapMode: RangeSlider.SnapAlways
            first.value: 0
            second.value: to
            enabled: !editor.exporting && !editor.previewing && !editor.dvr.busy
            first.handle: Grip { handle: range.first; Accessible.name: "Clip start" }
            second.handle: Grip { handle: range.second; Accessible.name: "Clip end" }
            background: Rectangle {
                color: "#66102133"
                radius: 10
                Item {
                    id: wave
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    readonly property var peaks: editor.cut.peaks || []
                    readonly property real gain: 0.85 / Math.max(0.01, Math.max.apply(null, Array.from(peaks)))
                    Rectangle {
                        x: range.first.position * parent.width
                        width: (range.second.position - range.first.position) * parent.width
                        height: parent.height
                        color: "#207df4d2"
                    }
                    Repeater {
                        model: wave.peaks.length
                        Rectangle {
                            required property int index
                            readonly property real pos: (index + 0.5) / wave.peaks.length
                            x: wave.width * pos - width / 2
                            width: wave.width / wave.peaks.length * 0.58
                            height: Math.max(2, wave.height * wave.peaks[index] * wave.gain)
                            anchors.verticalCenter: parent.verticalCenter
                            color: pos >= range.first.position && pos <= range.second.position ? app.mint : "#7793ae"
                            radius: 2
                        }
                    }
                }
            }
        }
        Row {
            width: parent.width
            LabelText { width: parent.width / 3; px: 20; text: "Start   " + editor.timeLabel(editor.offset + editor.fromMs) }
            LabelText {
                width: parent.width / 3
                horizontalAlignment: Text.AlignHCenter
                color: app.mint
                bold: true
                px: 20
                text: editor.timeLabel(editor.toMs - editor.fromMs) + " selected"
            }
            LabelText {
                width: parent.width / 3
                horizontalAlignment: Text.AlignRight
                px: 20
                text: "End   " + editor.timeLabel(editor.offset + editor.toMs)
            }
        }
        Row {
            spacing: 18
            ActionKey {
                objectName: "previewClip"
                text: editor.previewing ? "Stop preview" : "Preview selection"
                glyph: editor.previewing ? "" : "play"
                framed: true
                px: 20
                enabled: !editor.dvr.busy && (editor.previewing || editor.valid)
                opacity: enabled ? 1 : 0.5
                onClicked: editor.previewing ? editor.dvr.send("endPreview", {})
                    : editor.dvr.send("preview", {fromMs: editor.fromMs, toMs: editor.toMs})
            }
            ActionKey {
                text: "Select all"
                px: 20
                enabled: range.enabled
                opacity: enabled ? 1 : 0.5
                onClicked: range.setValues(0, editor.cut.durationMs)
            }
        }
        RecordField {
            id: clipTitle
            width: parent.width
            caption: "Clip title"
            fieldName: "clipTitle"
            maximumLength: 256
            text: editor.sourceName + " · Clip"
        }
        Row {
            spacing: 12
            RecordField {
                id: path
                width: 754
                caption: "New Opus file (.opus)  ·  Existing files won’t be overwritten"
                fieldName: "clipPath"
                Component.onCompleted: text = editor.dvr.settings.folder.replace(/[\\/]$/, "") + "/Clip-" + editor.stamp + ".opus"
            }
            ActionKey {
                width: 148
                anchors.bottom: parent.bottom
                text: "Browse…"
                framed: true
                onClicked: editor.dvr.choosePath("export", path.text)
            }
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 3
            visible: !!text
            text: editor.problem || editor.dvr.error
            color: "#ffccaa"
            px: 19
        }
        ActionKey {
            objectName: "exportClip"
            text: editor.exporting ? "Exporting…" : "Export clip"
            framed: true
            fill: app.mint
            ink: "#11243a"
            enabled: !editor.problem && !editor.exporting && !editor.dvr.busy
            opacity: enabled ? 1 : 0.5
            onClicked: editor.save()
        }
    }
}
