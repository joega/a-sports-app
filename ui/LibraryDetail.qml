import QtQuick
import QtQuick.Controls.Basic

Flickable {
    id: detail
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: content.height
    ScrollBar.vertical: ScrollBar {}
    readonly property string displayedId: row.id || ""
    onDisplayedIdChanged: contentY = 0
    required property var library
    readonly property var dvr: library.dvr
    readonly property var row: library.selected || ({})
    readonly property bool current: !!row.id && dvr.savedId === row.id
    readonly property bool active: row.status === "recording"
    readonly property bool playable: !!row.playable && !active
    readonly property bool canLocate: library.clips ? !playable && !!row.canLocate : row.status === "missing"
    readonly property var parts: row.showId ? library.rows.filter(r => r.showId === row.showId).slice().reverse() : []
    readonly property int partIndex: parts.findIndex(r => r.id === row.id)
    readonly property string part: parts.length > 1 ? "Part " + (partIndex + 1) + " of " + parts.length : ""
    readonly property var player: app.session.player

    function interruption() {
        if (parts.length < 2 || partIndex < 0) {
            if (row.status !== "partial" || !row.startedAt || !row.endedAt)
                return "";
            const start = new Date(row.startedAt);
            const end = new Date(row.endedAt);
            if (!(end > start))
                return "";
            return "Captured " + Qt.formatDateTime(start, "MMM d, HH:mm:ss")
                + " – " + Qt.formatDateTime(end, "MMM d, HH:mm:ss t");
        }
        const before = partIndex > 0;
        const previous = before ? parts[partIndex - 1] : row;
        const next = before ? row : parts[1];
        const elapsed = Date.parse(next.startedAt) - Date.parse(previous.endedAt);
        // Capture timestamps are wall-clock observations, not audio boundaries.
        const gap = elapsed > 0 && isFinite(elapsed)
            ? "about " + library.lengthText(Math.max(1, Math.round(elapsed / 1000))) + " between captures"
            : "gap length unknown";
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

    component Button: ActionKey {
        height: 42
        px: detail.width < 540 ? 17 : 19
        enabled: !detail.dvr.busy
        opacity: enabled ? 1 : 0.5
        onVisualFocusChanged: {
            if (!visualFocus || detail.contentHeight <= detail.height)
                return;
            const top = mapToItem(content, 0, 0).y;
            if (top < detail.contentY)
                detail.contentY = top;
            else if (top + height > detail.contentY + detail.height)
                detail.contentY = top + height - detail.height;
        }
    }
    Column {
        id: content
        width: detail.width - 16
        spacing: 10
        LabelText {
            width: parent.width
            text: detail.dvr.title(detail.row)
            px: 28
            bold: true
            maximumLineCount: 2
            wrapMode: Text.Wrap
        }
        LabelText {
            width: parent.width
            color: "#dce5f2"
            px: 19
            visible: !!text
            text: detail.part
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 3
            px: 19
            color: detail.active ? "#ff9898" : detail.row.reason || !detail.playable ? "#ffccaa" : app.mint
            text: {
                const r = detail.row;
                if (!r.id)
                    return "";
                if (detail.active)
                    return "Recording " + r.stationName + " until " + Qt.formatDateTime(new Date(r.captureEnd || r.plannedEnd), "MMM d, HH:mm t")
                        + (detail.dvr.managed ? ". Stay signed in and keep the computer awake."
                                              : ". Keep the app running and the computer awake.");
                const status = detail.library.stateText(r);
                if (!detail.playable)
                    return status + "   ·   " + (r.reason || "Audio unavailable");
                const seconds = detail.current ? detail.player.positionMs / 1000 : r.resumePosition;
                const progress = (seconds ? detail.library.lengthText(seconds) + " / " : "") + detail.library.lengthText(r.durationSeconds);
                return [status, progress, r.reason].filter(Boolean).join("   ·   ");
            }
        }
        LabelText {
            objectName: "interruptionDetail"
            width: parent.width
            visible: !!text
            text: detail.interruption()
            px: 19
            color: "#ffccaa"
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
        Flow {
            width: parent.width
            spacing: 8
            visible: detail.active || detail.playable || (detail.library.clips && !!detail.row.sourceRecordingId)
            Button {
                objectName: "stopRecord"
                visible: detail.active
                text: "Stop recording"
                dot: true
                framed: true
                onClicked: detail.send("stopRecord")
            }
            Button {
                objectName: "playSaved"
                visible: detail.playable && !detail.current
                framed: true
                ink: "#11243a"
                fill: app.mint
                glyph: "play"
                iconSize: 19
                text: detail.row.resumePosition ? "Resume" : "Play"
                onClicked: detail.send("playSaved")
            }
            Button {
                visible: detail.playable && (detail.current || !!detail.row.resumePosition)
                text: "Restart"
                objectName: "restartSaved"
                onClicked: detail.send("playSaved", {positionMs: 0, speed: detail.current ? detail.dvr.speed : 1})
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
                visible: detail.playable && !detail.library.clips
                objectName: "makeClip"
                framed: detail.current
                ink: detail.current ? app.mint : "white"
                text: "Clip"
                glyph: "clip"
                iconSize: 20
                onClicked: detail.dvr.openClip("recording", detail.row.id)
            }
            Button {
                visible: detail.current && !detail.library.clips
                objectName: "addBookmark"
                text: "Bookmark"
                glyph: "plus"
                iconSize: 18
                onClicked: detail.edit("bookmark")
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
                    ink: detail.dvr.speed === modelData ? app.mint : "white"
                    fill: detail.dvr.speed === modelData ? "#323fcfbd" : "transparent"
                    onClicked: detail.dvr.send("speed", {speed: modelData})
                }
            }
        }
        LabelText {
            visible: bookmarks.count > 0
            text: "Bookmarks"
            bold: true
            px: 20
        }
        ListView {
            id: bookmarks
            objectName: "savedBookmarks"
            width: parent.width
            height: Math.min(168, contentHeight)
            visible: count > 0
            model: detail.playable ? detail.row.bookmarks || [] : []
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
                    width: parent.width - 50
                    hint: "Play from " + mark.label
                    onClicked: detail.send("playSaved", {positionMs: Math.round(mark.modelData.position * 1000),
                        speed: detail.current ? detail.dvr.speed : 1})
                    LabelText {
                        x: 10
                        width: parent.width - 20
                        height: parent.height
                        px: 19
                        text: detail.library.lengthText(mark.modelData.position) + "    " + mark.label
                    }
                }
                Button {
                    objectName: "removeBookmark-" + mark.modelData.id
                    glyph: "close"
                    iconSize: 17
                    hint: "Remove bookmark " + mark.label
                    onClicked: detail.send("removeBookmark", {bookmarkId: mark.modelData.id})
                }
            }
        }
        Rectangle { visible: !detail.active; width: parent.width; height: 1; color: "#4affffff" }
        Flow {
            width: parent.width
            visible: !detail.active
            spacing: 8
            Button { objectName: "renameSaved"; text: "Rename"; onClicked: detail.edit("rename") }
            Button {
                objectName: "revealSaved"
                visible: detail.playable
                text: "Reveal"
                onClicked: detail.send("reveal")
            }
            Button {
                objectName: "locateSaved"
                visible: !detail.current && detail.canLocate
                text: "Locate file"
                onClicked: detail.edit("locate")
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
