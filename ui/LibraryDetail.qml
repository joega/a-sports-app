import QtQuick
import QtQuick.Controls.Basic
import "RecordingReliability.js" as Reliability

Flickable {
    id: detail
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: content.height
    ScrollBar.vertical: ScrollBar {}
    readonly property string displayedId: row.id || ""
    property bool filesExpanded: false
    onDisplayedIdChanged: {
        contentY = 0;
        filesExpanded = false;
        detailsToggle.expanded = Qt.binding(() => !!detail.part);
    }
    required property var library
    readonly property var dvr: library.dvr
    readonly property var row: library.selected || ({})
    readonly property bool current: !!row.id && dvr.savedId === row.id
    readonly property bool active: row.status === "recording"
    readonly property bool playable: !!row.playable && !active
    readonly property bool canLocate: library.clips ? !playable && !!row.canLocate : row.status === "missing"
    readonly property var parts: library.parts
    readonly property int partIndex: library.partIndex
    readonly property string part: parts.length > 1 && partIndex >= 0 ? "Part " + (partIndex + 1) + " of " + parts.length : ""
    readonly property var player: app.session.player

    function captureWindow(start, end, inProgress = false) {
        const from = new Date(start || "");
        const to = new Date(end || "");
        const format = "MMM d, yyyy HH:mm:ss t";
        const first = isFinite(from.getTime()) ? Qt.formatDateTime(from, format) : "—";
        if (inProgress)
            return first + " – in progress";
        if (first === "—")
            return first;
        if (!isFinite(to.getTime()))
            return first + " · end unknown";
        // Show both zone labels across a clock change, even on the same day.
        if (from.toDateString() === to.toDateString() && from.getTimezoneOffset() === to.getTimezoneOffset())
            return Qt.formatDateTime(from, "MMM d, yyyy HH:mm:ss") + " – " + Qt.formatDateTime(to, "HH:mm:ss t");
        return first + " – " + Qt.formatDateTime(to, format);
    }

    function captureReason(r) {
        // Keep the recorder's partial status. A slow connection may have
        // consumed only the early padding, or the start of the show itself.
        if (r.status !== "partial" || r.reason !== "started after capture window began")
            return Reliability.outcome(r);
        const offset = Date.parse(r.startedAt) - Date.parse(r.plannedStart);
        if (!isFinite(offset))
            return r.reason;
        if (offset === 0)
            return "Started on time without pre-roll";
        const seconds = Math.abs(offset) / 1000;
        const amount = seconds < 1 ? "under 1s" : seconds < 60 ? Math.floor(seconds) + "s" : library.lengthText(seconds);
        return offset < 0 ? "Started during pre-roll, " + amount + " before the show"
                          : "Started " + amount + " after the scheduled start";
    }

    function interruption() {
        if (!part)
            return "";
        const before = partIndex > 0;
        const previous = before ? parts[partIndex - 1] : row;
        const next = before ? row : parts[1];
        const elapsed = Date.parse(next.startedAt) - Date.parse(previous.endedAt);
        // Capture timestamps are wall-clock observations, not audio boundaries.
        const gap = !(elapsed > 0) ? "gap length unknown" : elapsed < 500 ? "under 1s between captures"
            : "about " + library.lengthText(Math.round(elapsed / 1000)) + " between captures";
        const neighbor = before ? previous : next;
        return "Interrupted · " + gap + " · Part " + (before ? partIndex : 2)
            + " " + library.stateText(neighbor).toLowerCase();
    }

    function send(action, extra = {}) {
        dvr.send(action, Object.assign({id: row.id, kind: library.kind}, extra));
    }
    function edit(action) {
        dvr.edit(action, library.kind, row);
    }

    function revealControl(control) {
        if (contentHeight <= height)
            return;
        const top = control.mapToItem(content, 0, 0).y;
        if (top < contentY)
            contentY = top;
        else if (top + control.height > contentY + height)
            contentY = top + control.height - height;
    }

    component Button: ActionKey {
        height: 42
        px: detail.width < 540 ? 17 : 19
        enabled: !detail.dvr.busy
        opacity: enabled ? 1 : 0.5
        onVisualFocusChanged: if (visualFocus) detail.revealControl(this)
    }
    component Field: Flow {
        required property string caption
        property alias value: fieldValue.text
        property alias valueName: fieldValue.objectName
        width: parent.width
        spacing: 4
        LabelText {
            width: 130
            px: 17
            color: app.design.subtle
            text: parent.caption
        }
        LabelText {
            id: fieldValue
            width: parent.width < 460 ? parent.width : parent.width - 134
            px: 17
            wrapMode: Text.Wrap
        }
    }
    Column {
        id: content
        width: detail.width - 16
        spacing: 10
        LabelText {
            width: parent.width
            text: detail.dvr.title(detail.row)
            px: detail.width < 540 ? app.design.section : app.design.title
            bold: true
            maximumLineCount: 2
            wrapMode: Text.Wrap
        }
        Flow {
            width: parent.width
            spacing: 8
            visible: !!detail.part
            LabelText {
                height: 42
                color: app.mint
                px: 19
                bold: true
                text: detail.part
            }
            Button {
                objectName: "prevPart"
                text: "Previous"
                hint: "Previous part"
                framed: true
                visible: detail.partIndex > 0
                onClicked: detail.library.selectPart(detail.parts[detail.partIndex - 1].id)
            }
            Button {
                objectName: "nextPart"
                text: "Next"
                hint: "Next part"
                framed: true
                visible: detail.partIndex >= 0 && detail.partIndex + 1 < detail.parts.length
                onClicked: detail.library.selectPart(detail.parts[detail.partIndex + 1].id)
            }
        }
        LabelText {
            objectName: "captureStatus"
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 3
            px: 19
            color: detail.active ? "#ff9898" : Reliability.stopped(detail.row) ? "#dce5f2" : detail.row.reason || !detail.playable ? "#ffccaa" : app.mint
            text: {
                const r = detail.row;
                if (!r.id)
                    return "";
                if (detail.active) {
                    const end = new Date(r.captureEnd || r.plannedEnd || "");
                    const until = isFinite(end.getTime()) ? " until " + Qt.formatDateTime(end, "MMM d, HH:mm t") : "";
                    return "Recording " + r.stationName + until
                        + (detail.dvr.managed ? ". Stay signed in and keep the computer awake."
                                              : ". Keep the app running and the computer awake.");
                }
                const status = Reliability.stopped(r) ? qsTr("Recording stopped") : detail.library.stateText(r);
                if (!detail.playable)
                    return status + "   ·   " + (Reliability.outcome(r) || "Audio unavailable");
                const seconds = detail.current ? detail.player.positionMs / 1000 : r.resumePosition;
                const progress = (seconds ? detail.library.lengthText(seconds) + " / " : "") + detail.library.lengthText(r.durationSeconds);
                return [status, progress, detail.captureReason(r)].filter(Boolean).join("   ·   ");
            }
        }
        LabelText {
            objectName: "captureGuidance"
            visible: !!text
            width: parent.width
            wrapMode: Text.Wrap
            px: 18
            color: app.design.muted
            text: !detail.row.id || detail.library.clips ? "" : [
                detail.active ? "" : Reliability.guidance(detail.row),
                detail.dvr.available ? Reliability.recurring(detail.row, detail.dvr.schedules) : ""
            ].filter(Boolean).join("  ·  ")
        }
        LabelText {
            objectName: "interruptionDetail"
            width: parent.width
            visible: !!text
            text: detail.interruption()
            px: 19
            color: "#ffccaa"
            wrapMode: Text.Wrap
        }
        LabelText {
            width: parent.width
            visible: detail.active && !!text
            text: detail.dvr.masked ? "" : detail.row.extensionStatus || (detail.row.autoExtend ? qsTr("Auto overtime on · Keep the app open") : "")
            wrapMode: Text.Wrap
            color: app.design.subtle
            px: 18
        }
        ShowPlayback {
            library: detail.library
            width: parent.width
            onFocused: detail.revealControl(this)
        }
        Flow {
            width: parent.width
            spacing: 8
            visible: detail.active || detail.playable || detail.canLocate || (detail.library.clips && !!detail.row.sourceRecordingId)
            Button {
                objectName: "locateSaved"
                visible: !detail.current && detail.canLocate
                framed: true
                text: "Locate file"
                onClicked: detail.edit("locate")
            }
            Button {
                objectName: "listenGrowing"
                visible: detail.active && !detail.current
                enabled: !!detail.row.growingFrames && !detail.dvr.busy
                fill: app.mint
                ink: app.design.ink
                text: !detail.row.growingFrames ? qsTr("Waiting for audio…")
                    : detail.row.resumePosition ? qsTr("Resume %1").arg(detail.library.lengthText(detail.row.resumePosition))
                    : qsTr("Listen from beginning")
                onClicked: detail.dvr.listenGrowing(detail.row)
            }
            Button {
                objectName: "restartGrowing"
                visible: detail.active && (detail.current || !!detail.row.resumePosition)
                text: qsTr("From beginning")
                onClicked: detail.dvr.listenGrowing(detail.row, true)
            }
            Button {
                objectName: "stopRecord"
                visible: detail.active
                text: "Stop recording"
                dot: true
                framed: true
                onClicked: detail.edit("stopRecord")
            }
            Repeater {
                model: detail.active ? [15, 30] : []
                Button {
                    required property int modelData
                    objectName: "extendRecord" + modelData
                    text: qsTr("+%1 min").arg(modelData)
                    hint: qsTr("Extend this recording by %1 minutes").arg(modelData)
                    framed: true
                    onClicked: detail.send("extendRecord", {durationMinutes: modelData})
                }
            }
            Button {
                objectName: "playSaved"
                // Avoid two resume buttons for the same file and playhead.
                visible: detail.playable && !detail.current
                    && (!detail.library.hasShowAction || detail.library.showTarget.id !== detail.row.id
                        || detail.library.showPosition !== (detail.row.resumePosition || 0))
                framed: true
                ink: detail.library.hasShowAction ? app.design.text : app.design.ink
                fill: detail.library.hasShowAction ? "transparent" : app.mint
                glyph: "play"
                iconSize: 19
                text: (detail.row.resumePosition ? "Resume" : "Play") + (detail.library.hasShowAction ? " part" : "")
                onClicked: detail.send("playSaved")
            }
            Button {
                visible: detail.playable && (detail.current || !!detail.row.resumePosition)
                text: detail.part ? "Restart part" : "Restart"
                objectName: "restartSaved"
                framed: detail.current
                glyph: detail.current ? "refresh" : ""
                iconSize: 17
                onClicked: detail.send("playSaved", {positionMs: 0, speed: detail.current ? detail.dvr.speed : 1})
            }
            Button {
                objectName: "recordingMoments"
                visible: detail.playable && !detail.library.clips && !!detail.row.gameId && !app.compact && !detail.dvr.masked
                text: qsTr("Game moments")
                onClicked: app.openRecordingMoments(detail.row.id)
            }
            Button {
                objectName: "playOriginal"
                visible: detail.library.clips && !!detail.row.sourceRecordingId
                enabled: visible && !detail.dvr.busy && detail.dvr.canPlayOriginal(detail.row)
                text: "Play original"
                hint: enabled ? "Play the recording from the clip start" : "Original recording unavailable"
                onClicked: detail.dvr.playOriginal(detail.row)
            }
            Button {
                visible: detail.playable
                objectName: "makeClip"
                framed: detail.current
                ink: detail.current ? app.mint : "white"
                text: detail.library.clips ? "Trim a copy" : "Clip"
                glyph: "clip"
                iconSize: 20
                onClicked: detail.dvr.openClip(detail.library.kind, detail.row.id)
            }
            Button {
                visible: detail.current && !detail.active && !detail.library.clips
                objectName: "addBookmark"
                framed: true
                text: "Bookmark"
                glyph: "plus"
                iconSize: 18
                onClicked: detail.edit("bookmark")
            }
        }
        Field {
            visible: detail.library.clips && !!detail.row.sourceRecordingId
            caption: "Original"
            valueName: "clipSource"
            value: {
                if (!visible)
                    return "";
                const ms = Math.round(detail.row.sourceStart * 1000);
                const title = detail.dvr.title({label: detail.row.sourceTitle, stationName: detail.row.stationName});
                return title + "   ·   " + detail.library.lengthText(ms / 1000) + "." + String(ms % 1000).padStart(3, "0");
            }
        }
        Row {
            visible: detail.current
            spacing: 6
            LabelText { text: "Speed"; px: 19; height: 44; width: 75 }
            Repeater {
                id: speeds
                model: [0.75, 1, 1.25, 1.5, 1.75, 2]
                Button {
                    required property real modelData
                    objectName: "savedSpeed-" + modelData
                    width: Math.min(78, (content.width - 75) / speeds.count - 6)
                    text: modelData + "×"
                    framed: true
                    highlighted: detail.dvr.speed === modelData
                    px: content.width < 435 ? 15 : 18
                    fill: highlighted ? app.mint : app.design.surface
                    ink: highlighted ? app.design.ink : app.design.text
                    Accessible.checked: highlighted
                    onClicked: detail.dvr.send("speed", {speed: modelData})
                }
            }
        }
        LabelText {
            visible: bookmarks.count > 0
            text: qsTr("Bookmarks  ·  %1").arg(bookmarks.count)
            bold: true
            px: 20
        }
        ListView {
            id: bookmarks
            objectName: "savedBookmarks"
            width: parent.width
            height: Math.min(168, contentHeight)
            visible: count > 0
            model: detail.playable || detail.active ? detail.row.bookmarks || [] : []
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: Row {
                id: mark
                required property var modelData
                readonly property string label: detail.dvr.masked ? "Bookmark" : modelData.name
                width: bookmarks.width - 18
                Button {
                    objectName: "jumpBookmark-" + mark.modelData.id
                    width: parent.width - removeMark.width
                    hint: qsTr("Play from %1 · %2").arg(stamp.text).arg(mark.label)
                    enabled: !detail.dvr.busy && detail.library.canPlayBookmark(detail.row, mark.modelData)
                    onClicked: detail.library.playBookmark(detail.row, mark.modelData)
                    Glyph {
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        name: "play"
                        width: 15
                        height: width
                        ink: app.mint
                    }
                    LabelText {
                        id: stamp
                        x: 32
                        height: parent.height
                        px: 17
                        color: app.mint
                        text: detail.library.lengthText(mark.modelData.position)
                    }
                    LabelText {
                        x: Math.max(100, stamp.x + stamp.width + 12)
                        width: Math.max(0, parent.width - x - 8)
                        height: parent.height
                        px: 18
                        text: mark.label
                    }
                }
                Button {
                    id: removeMark
                    readonly property bool confirming: detail.library.pendingRemoval === detail.row.id + "/" + mark.modelData.id
                    objectName: "removeBookmark-" + mark.modelData.id
                    glyph: confirming ? "" : "close"
                    text: confirming ? "Confirm" : ""
                    ink: confirming ? "#ff9898" : "white"
                    iconSize: 17
                    hint: (confirming ? "Confirm removal of " : "Remove bookmark ") + mark.label
                    onClicked: detail.library.removeBookmark(detail.row.id, mark.modelData.id)
                }
            }
        }
        Button {
            id: detailsToggle
            objectName: "recordingDetails"
            visible: !!detail.row.id && !detail.library.clips
            enabled: true
            // Interrupted shows make timing useful when checking gaps between parts.
            property bool expanded: !!detail.part
            hint: expanded ? qsTr("Hide recording details") : qsTr("Show recording details")
            glyph: expanded ? "down" : "right"
            iconSize: 16
            text: qsTr("Recording details")
            ink: app.design.muted
            px: app.design.body
            onClicked: expanded = !expanded
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => {
                if (event.key === Qt.Key_Space)
                    event.accepted = true;
            }
        }
        Column {
            width: parent.width
            spacing: app.design.gap
            visible: detailsToggle.visible && detailsToggle.expanded
            Field {
                caption: "Planned show"
                valueName: "plannedShow"
                value: detail.captureWindow(detail.row.plannedStart, detail.row.plannedEnd)
            }
            Field {
                caption: "With padding"
                valueName: "paddedCapture"
                value: detail.captureWindow(detail.row.captureStart || detail.row.plannedStart,
                                            detail.row.captureEnd || detail.row.plannedEnd)
            }
            Field {
                caption: "Actual capture"
                valueName: "actualCapture"
                value: detail.captureWindow(detail.row.startedAt, detail.row.endedAt, detail.active)
            }
            Field {
                caption: "Audio"
                visible: !!detail.row.durationSeconds || !!detail.row.bytes
                value: {
                    const count = detail.row.bookmarks?.length || 0;
                    return [detail.library.lengthText(detail.active ? (detail.row.growingFrames || 0) / 48000 : detail.row.durationSeconds),
                            Qt.locale().formattedDataSize(detail.row.bytes || 0, 1),
                            count + (count === 1 ? " bookmark" : " bookmarks")].join("   ·   ");
                }
            }
            Field {
                caption: "Last position"
                visible: !!detail.row.resumePosition
                value: detail.library.lengthText(detail.row.resumePosition)
            }
            Field {
                caption: "File"
                valueName: "recordingFilename"
                visible: !!value
                value: detail.dvr.masked ? "" : detail.row.filename || ""
            }
        }
        Rectangle { visible: !detail.active; width: parent.width; height: 1; color: app.design.divider }
        Button {
            id: fileActions
            objectName: "fileActions"
            visible: !detail.active && !!detail.row.id
            glyph: detail.filesExpanded ? "down" : "right"
            text: qsTr("File actions")
            hint: detail.filesExpanded ? qsTr("Hide file actions") : qsTr("Show file actions")
            iconSize: 16
            px: app.design.body
            ink: app.design.muted
            onClicked: {
                detail.filesExpanded = !detail.filesExpanded;
                if (detail.filesExpanded)
                    Qt.callLater(() => { if (fileTools.visible) detail.revealControl(fileTools); });
            }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onShortcutOverride: event => {
                if (event.key === Qt.Key_Space)
                    event.accepted = true;
            }
        }
        Flow {
            id: fileTools
            width: parent.width
            visible: fileActions.visible && detail.filesExpanded
            spacing: 8
            Button {
                objectName: "keepSaved"
                visible: !detail.library.clips && !!detail.row.id
                text: app.profile?.retention?.keep?.includes(detail.row.id) ? qsTr("Kept · Change…") : qsTr("Keep…")
                onClicked: {
                    detail.dvr.retentionId = detail.row.id;
                    app.overlay = "Retention";
                }
            }
            Button { objectName: "renameSaved"; text: "Rename"; onClicked: detail.edit("rename") }
            Button {
                objectName: "revealSaved"
                visible: detail.playable
                text: "Reveal"
                onClicked: detail.send("reveal")
            }
            Button {
                objectName: "removeSaved"
                visible: !detail.current
                text: "Remove entry"
                onClicked: detail.edit("remove")
            }
            Button {
                objectName: "deleteSaved"
                visible: !detail.current && detail.playable
                text: "Delete audio"
                ink: "#ff9898"
                onClicked: detail.edit("delete")
            }
        }
    }
}
