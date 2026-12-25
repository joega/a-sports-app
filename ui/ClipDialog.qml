import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: editor
    objectName: "clipEditor"
    panelWidth: 980
    panelHeight: controls.implicitHeight + 126
    readonly property bool trimming: cut.kind === "clip"
    title: cut.moment ? qsTr("Clip a game moment") : trimming ? "Trim a copy" : cut.kind === "live" ? "Clip live history" : "Clip a recording"
    readonly property var dvr: app.dvr
    readonly property var cut: dvr.cut
    readonly property int fromMs: Math.round(range.first.value)
    readonly property int toMs: Math.round(range.second.value)
    readonly property double offset: trimming ? cut.windowStartMs || 0 : Math.round(cut.sourceStart * 1000)
    readonly property bool valid: fromMs < toMs && toMs <= cut.durationMs
    readonly property bool previewing: dvr.previewing
    readonly property string sourceName: dvr.title(trimming ? dvr.clips.find(r => r.id === cut.id)
        : {label: cut.sourceTitle, id: cut.id})
    readonly property string stamp: Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss-zzz")
    readonly property string problem: !valid ? "Choose an end after the start."
        : !clipTitle.text.trim() ? "Enter a title."
        : !/\.opus$/i.test(path.text.trim()) ? "Enter a new filename ending in .opus." : ""
    property bool exporting: false
    property string markError: ""

    readonly property int duration: cut.durationMs
    readonly property var peaks: Array.from(cut.detail || cut.peaks)
    // Start with the last 30 seconds at the playhead. A new recording
    // without a resume point starts with its first 30 seconds.
    readonly property int initialEnd: cut.moment ? Math.min(duration, cut.playheadMs + 18000)
        : trimming ? duration : cut.playheadMs >= 500 ? Math.min(duration, cut.playheadMs) : Math.min(duration, 30000)
    property int previewFromMs: 0
    property int previewToMs: 0
    property int positionMs: Math.min(duration, cut.playheadMs ?? duration)
    readonly property int cursorMs: previewing
        ? Math.min(previewToMs, previewFromMs + (dvr.service?.previewMs ?? 0)) : positionMs
    property int spanMs: duration
    property int leftMs: 0
    readonly property bool editable: !exporting && !dvr.busy

    onCursorMsChanged: {
        if (previewing && (cursorMs < leftMs || cursorMs > leftMs + spanMs))
            leftMs = Math.max(0, Math.min(duration - spanMs, cursorMs - Math.floor(spanMs / 2)));
    }

    function locate(ms, center = false) {
        markError = "";
        positionMs = Math.max(0, Math.min(duration, Math.round(ms)));
        if (center || positionMs < leftMs || positionMs > leftMs + spanMs)
            leftMs = Math.max(0, Math.min(duration - spanMs, positionMs - Math.floor(spanMs / 2)));
    }
    function zoom() {
        const closeUp = Math.min(2000, Math.round(duration / 4));
        spanMs = spanMs > 10000 ? 10000 : spanMs > closeUp ? closeUp : duration;
        locate(cursorMs, true);
        detail.forceActiveFocus();
    }
    function setEdge(start, ms) {
        if (!editable)
            return;
        if (start)
            range.first.value = Math.max(0, Math.min(toMs - 1, ms));
        else
            range.second.value = Math.min(duration, Math.max(fromMs + 1, ms));
        locate(start ? fromMs : toMs);
    }
    function mark(start) {
        if (start ? cursorMs >= toMs : cursorMs <= fromMs) {
            markError = start ? "Set the start before the end." : "Set the end after the start.";
            return;
        }
        setEdge(start, cursorMs);
    }
    function preview(first, last, loop = false) {
        if (!editable || first >= last)
            return;
        detail.forceActiveFocus();
        const selection = {fromMs: first, toMs: last};
        if (loop)
            selection.loop = true;
        if (dvr.send("preview", selection)) {
            previewFromMs = first;
            previewToMs = last;
            locate(first, true);
        }
    }
    function previewEdge(ms) {
        preview(Math.max(0, ms - 2000), Math.min(duration, ms + 2000));
        locate(ms, true);
    }
    function togglePreview(loop = false) {
        if (previewing) {
            locate(cursorMs);
            detail.forceActiveFocus();
            dvr.send("endPreview", {});
        } else {
            preview(fromMs, toMs, loop);
        }
    }
    function nudge(event) {
        if (event.key !== Qt.Key_Right && event.key !== Qt.Key_Left)
            return 0;
        event.accepted = true;
        return (event.key === Qt.Key_Right ? 1 : -1) * (event.modifiers & Qt.ShiftModifier ? 1000 : 50);
    }
    Shortcut {
        sequence: "Ctrl+P"
        autoRepeat: false
        enabled: editor.editable && !["clipTitle", "clipPath"].includes(app.activeFocusItem?.objectName)
        onActivated: editor.togglePreview(true)
    }
    Keys.onPressed: event => {
        if (!editable || event.modifiers !== Qt.NoModifier || event.isAutoRepeat
                || ["clipTitle", "clipPath"].includes(app.activeFocusItem?.objectName))
            return;
        if (event.key === Qt.Key_I || event.key === Qt.Key_O)
            mark(event.key === Qt.Key_I);
        else if (event.key === Qt.Key_P)
            togglePreview();
        else
            return;
        event.accepted = true;
    }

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
    component Grip: ControlSurface {
        required property var handle
        required property bool start
        objectName: start ? "clipStart" : "clipEnd"
        onActiveFocusChanged: if (activeFocus) editor.locate(handle.value, true)
        width: 20
        height: range.height
        y: 0
        x: range.leftPadding + handle.visualPosition * (range.availableWidth - width)
        radius: 7
        color: handle.pressed ? "white" : app.mint
        focused: activeFocus
        outlined: false
        border.color: "white"
        Keys.onPressed: event => {
            const delta = editor.nudge(event);
            if (delta)
                editor.setEdge(start, handle.value + delta);
        }
        Rectangle { anchors.centerIn: parent; width: 3; height: 35; radius: 2; color: "#11243a" }
    }
    component ClipButton: ActionKey {
        px: 19
        framed: true
        enabled: editor.editable
        opacity: enabled ? 1 : .5
    }
    Column {
        id: controls
        width: parent.width
        spacing: 9
        Row {
            width: parent.width
            spacing: 16
            LabelText {
                id: selectedLength
                px: 25
                color: app.mint
                bold: true
                text: editor.timeLabel(editor.toMs - editor.fromMs) + " selected"
            }
            LabelText {
                width: parent.width - selectedLength.width - 16
                px: 23
                bold: true
                text: editor.sourceName
            }
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            px: 19
            color: "#c4d5e2"
            text: (editor.trimming ? "Times are relative to this clip."
                : editor.cut.kind === "live" ? "Live history is frozen." : "Times are relative to the recording.")
                + " Drag the handles or click the lower waveform.\nUse ← or → to move a handle or the cursor by 50 ms. Hold Shift to move by one second."
        }
        LabelText { text: "Overview"; px: 20; bold: true }
        RangeSlider {
            id: range
            objectName: "clipRange"
            width: parent.width
            height: 78
            padding: 0
            from: 0
            to: editor.duration
            stepSize: 1
            snapMode: RangeSlider.SnapAlways
            first.value: editor.trimming ? 0 : editor.cut.moment ? Math.max(0, editor.cut.playheadMs - 12000)
                : Math.max(0, editor.initialEnd - 30000)
            second.value: editor.initialEnd
            enabled: editor.editable && !editor.previewing
            first.handle: Grip { handle: range.first; start: true; Accessible.name: "Clip start" }
            second.handle: Grip { handle: range.second; start: false; Accessible.name: "Clip end" }
            first.onMoved: editor.setEdge(true, range.first.value)
            second.onMoved: editor.setEdge(false, range.second.value)
            background: ClipWave {
                x: 10
                width: range.width - 20
                height: range.height
                peaks: Array.from(editor.cut.peaks)
                duration: editor.duration
                firstMs: 0
                lastMs: duration
                fromMs: editor.fromMs
                toMs: editor.toMs
                cursorMs: editor.cursorMs
            }
        }
        Row {
            width: parent.width
            LabelText { width: parent.width / 3; px: 20; text: "Start   " + editor.timeLabel(editor.offset + editor.fromMs) }
            LabelText {
                width: parent.width / 3
                horizontalAlignment: Text.AlignHCenter
                color: "#ffcc88"
                px: 19
                text: "Cursor   " + editor.timeLabel(editor.offset + editor.cursorMs)
            }
            LabelText {
                width: parent.width / 3
                horizontalAlignment: Text.AlignRight
                px: 20
                text: "End   " + editor.timeLabel(editor.offset + editor.toMs)
            }
        }
        Row {
            spacing: 12
            LabelText {
                width: 258
                height: 48
                px: 20
                bold: true
                text: "Selection"
            }
            ClipButton {
                objectName: "markStart"
                text: "Set start · I"
                onClicked: editor.mark(true)
            }
            ClipButton {
                objectName: "markEnd"
                text: "Set end · O"
                onClicked: editor.mark(false)
            }
            ClipButton {
                objectName: "clipZoom"
                text: editor.spanMs === editor.duration ? "Zoom in" : editor.spanMs > 2000 ? "Zoom closer" : "Full view"
                onClicked: editor.zoom()
            }
            ClipButton {
                objectName: "selectAllClip"
                framed: false
                text: "Select all"
                onClicked: {
                    editor.markError = "";
                    range.setValues(0, editor.duration);
                }
            }
        }
        ClipWave {
            id: detail
            objectName: "clipCursor"
            width: parent.width
            height: 90
            activeFocusOnTab: true
            Accessible.role: Accessible.Slider
            Accessible.name: "Clip cursor"
            Accessible.description: editor.timeLabel(editor.offset + editor.cursorMs)
            Accessible.onIncreaseAction: if (scrub.enabled) editor.locate(editor.cursorMs + 50)
            Accessible.onDecreaseAction: if (scrub.enabled) editor.locate(editor.cursorMs - 50)
            peaks: editor.peaks
            duration: editor.duration
            firstMs: editor.leftMs
            lastMs: firstMs + editor.spanMs
            fromMs: editor.fromMs
            toMs: editor.toMs
            cursorMs: editor.cursorMs
            Keys.onPressed: event => {
                const delta = editor.nudge(event);
                if (delta && scrub.enabled)
                    editor.locate(cursorMs + delta);
            }
            MouseArea {
                id: scrub
                anchors.fill: parent
                enabled: editor.editable && !editor.previewing
                cursorShape: Qt.SizeHorCursor
                function seek(x) {
                    editor.locate(detail.firstMs + Math.max(0, Math.min(1, x / width)) * detail.span);
                }
                onPressed: mouse => { detail.forceActiveFocus(); seek(mouse.x); }
                onPositionChanged: mouse => { if (pressed) seek(mouse.x); }
            }
        }
        Row {
            width: parent.width
            LabelText { width: parent.width / 2; px: 18; text: editor.timeLabel(editor.offset + detail.firstMs) }
            LabelText {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                px: 18
                text: editor.timeLabel(editor.offset + detail.lastMs)
            }
        }
        Row {
            spacing: 14
            ClipButton {
                objectName: "previewClip"
                text: editor.previewing ? "Stop preview · P" : "Preview selection · P"
                glyph: editor.previewing ? "" : "play"
                enabled: editor.editable && (editor.previewing || editor.valid)
                onClicked: editor.togglePreview()
            }
            ClipButton {
                objectName: "loopClip"
                text: "Loop"
                hint: "Repeat the selection until stopped"
                enabled: editor.editable && !editor.previewing && editor.valid
                onClicked: editor.togglePreview(true)
            }
            ClipButton {
                objectName: "previewStart"
                text: "Preview start"
                hint: "Hear up to two seconds on either side of the start"
                onClicked: editor.previewEdge(editor.fromMs)
            }
            ClipButton {
                objectName: "previewEnd"
                text: "Preview end"
                hint: "Hear up to two seconds on either side of the end"
                onClicked: editor.previewEdge(editor.toMs)
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        RecordField {
            id: clipTitle
            width: parent.width
            caption: "Clip title"
            fieldName: "clipTitle"
            maximumLength: 256
            text: editor.sourceName + (editor.trimming ? " · Trimmed" : " · Clip")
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
            text: editor.markError || editor.problem || editor.dvr.error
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
