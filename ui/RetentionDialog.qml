import QtQuick
import "Retention.js" as Retention

SportsDialog {
    id: form
    title: qsTr("Recording cleanup")
    panelHeight: content.implicitHeight + 132
    readonly property var dvr: app.dvr
    readonly property var settings: app.profile?.retention ?? ({})
    readonly property var kept: Array.from(settings.keep ?? [])
    readonly property var selected: dvr.recordings.find(r => r.id === dvr.retentionId)
    readonly property bool ready: dvr.available && settings.days !== undefined && !dvr.busy && !dvr.previewing
    readonly property var rows: Retention.preview(dvr.recordings, dvr.clips, dvr.savedId, settings, Date.now())
    property int index: 0
    readonly property int current: Math.min(index, rows.length - 1)
    readonly property var row: rows[current]
    property var pendingRow: null
    property string reviewed: ""
    property bool stale: false
    property string warning: ""
    readonly property var shown: pendingRow || row
    readonly property bool unchanged: matchesReview && !stale
    readonly property bool matchesReview: !!pendingRow && !!row && ready
        && reviewed === Retention.fingerprint(row, dvr.state.revision, settings.days)
    // After the target changes, stopping playback or reconnecting must not revive
    // an earlier confirmation, even if the same recording qualifies again.
    onMatchesReviewChanged: if (!matchesReview && pendingRow) stale = true
    function save(days, ids) {
        warning = "";
        if (!app.profile.saveRetention(days, ids))
            warning = qsTr("Could not save your choices. Check the profile and reopen the app.");
        else
            index = 0;
    }
    function toggle(id) {
        save(settings.days, kept.includes(id) ? kept.filter(k => k !== id) : kept.concat([id]));
    }
    function confirmDelete() {
        const id = pendingRow?.id;
        if (!unchanged || !app.profile.retentionCurrent()
                || !Retention.preview(dvr.recordings, dvr.clips, dvr.savedId, settings, Date.now()).some(r => r.id === id)) {
            warning = qsTr("Your library or Keep choices changed. Review again before deleting.");
        } else {
            dvr.send("delete", {kind: "recording", id});
        }
        pendingRow = null;
    }
    component Button: ActionKey {
        framed: true
        px: 19
        enabled: form.ready && !form.pendingRow
        opacity: enabled ? 1 : 0.5
    }
    component Note: LabelText {
        width: parent.width
        wrapMode: Text.Wrap
        px: 20
        color: "#c4d5e2"
    }
    Column {
        id: content
        width: parent.width
        spacing: 16
        Row {
            visible: !!form.selected
            spacing: 16
            Button {
                objectName: "retentionToggle"
                text: form.kept.includes(form.selected?.id) ? qsTr("Remove Keep") : qsTr("Keep recording")
                onClicked: form.toggle(form.selected.id)
            }
            LabelText {
                height: 48
                width: content.width - 254
                text: form.dvr.title(form.selected)
                bold: true
            }
        }
        Note {
            text: qsTr("Review recordings after this much time has passed since both recording and finishing playback. Nothing is deleted automatically.")
        }
        Row {
            spacing: 12
            Repeater {
                model: [0, 7, 30, 90]
                Button {
                    required property int modelData
                    objectName: "retentionDays" + modelData
                    text: modelData ? qsTr("%1 days").arg(modelData) : qsTr("Off")
                    checked: form.settings.days === modelData
                    fill: checked ? "#376059" : "transparent"
                    ink: checked ? app.mint : "white"
                    onClicked: form.save(modelData, form.kept)
                }
            }
        }
        Note {
            text: qsTr("Keep protects a recording from cleanup. Playing, incomplete, missing, multipart and bookmarked recordings and clip sources are excluded.")
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        LabelText {
            width: parent.width
            bold: true
            text: form.settings.days === undefined ? qsTr("Keep settings unavailable. Cleanup is disabled.")
                : !form.dvr.available ? qsTr("Library unavailable")
                : !form.settings.days ? qsTr("Cleanup is off")
                : form.pendingRow ? qsTr("Permanently delete this recording?")
                : !form.rows.length ? qsTr("No recordings qualify")
                : qsTr("Review %1 of %2 · %3 MB total").arg(form.current + 1).arg(form.rows.length)
                    .arg((form.rows.reduce((n, r) => n + r.bytes, 0) / 1000000).toFixed(1))
        }
        Column {
            visible: !!form.shown && form.dvr.available
            width: parent.width
            spacing: 10
            LabelText {
                width: parent.width
                text: form.dvr.title(form.shown)
                bold: true
            }
            Note {
                text: !form.shown ? "" : qsTr("Recorded %1 · Last played %2 · %3 MB")
                    .arg(Qt.formatDateTime(new Date(form.shown.endedAt), "MMM d, yyyy HH:mm"))
                    .arg(Qt.formatDateTime(new Date(form.shown.lastPlayedAt), "MMM d, yyyy HH:mm"))
                    .arg((form.shown.bytes / 1000000).toFixed(1))
            }
            Row {
                visible: !form.pendingRow
                spacing: 12
                Button {
                    text: qsTr("Previous")
                    enabled: form.ready && form.current > 0
                    onClicked: form.index = form.current - 1
                }
                Button {
                    text: qsTr("Next")
                    enabled: form.ready && form.current + 1 < form.rows.length
                    onClicked: form.index = form.current + 1
                }
                Button {
                    text: qsTr("Keep")
                    objectName: "retentionKeep"
                    onClicked: form.toggle(form.row.id)
                }
                Button {
                    text: qsTr("Delete…")
                    objectName: "retentionReview"
                    onClicked: {
                        form.warning = "";
                        form.stale = false;
                        form.reviewed = Retention.fingerprint(form.row, form.dvr.state.revision, form.settings.days);
                        form.pendingRow = form.row;
                        cancel.forceActiveFocus(Qt.TabFocusReason);
                    }
                }
            }
            Note {
                visible: !!form.pendingRow
                text: form.unchanged ? qsTr("This removes the library entry and its audio file. You cannot undo this.")
                    : qsTr("The library changed. Cancel and review again.")
                color: "#ffccaa"
            }
            Row {
                visible: !!form.pendingRow
                spacing: 12
                Button {
                    id: cancel
                    objectName: "retentionCancel"
                    text: qsTr("Cancel")
                    enabled: true
                    onClicked: form.pendingRow = null
                }
                Button {
                    objectName: "retentionConfirm"
                    text: qsTr("Delete recording")
                    enabled: form.unchanged
                    ink: "#ffccaa"
                    onClicked: form.confirmDelete()
                }
            }
        }
        Note {
            text: form.warning || form.dvr.problem || ""
            color: "#ffccaa"
            visible: !!text
        }
    }
}
