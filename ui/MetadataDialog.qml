import QtQuick

SportsDialog {
    id: form
    panelWidth: 1160
    panelHeight: columns.y + columns.implicitHeight + 128
    title: "Back up or restore recording metadata"
    readonly property var dvr: app.dvr
    readonly property var metadata: dvr.state.metadata ?? ({})
    readonly property var backups: metadata.backups ?? []
    readonly property bool writable: !!metadata.writable
    readonly property bool idle: !dvr.busy && !dvr.activeCount && !!dvr.service?.ready
    property string pending: ""
    property string source: ""
    property string token: ""
    property string previousToken: ""
    property string feedback: ""
    readonly property var review: token && token === metadata.preview?.token ? metadata.preview : null
    readonly property string warning: dvr.problem || metadata.error || dvr.state.error
        || (dvr.activeCount ? "Finish recording before previewing a restore." : "")

    function request(action, fields, name = "") {
        if (dvr.busy)
            return;
        previousToken = metadata.preview?.token || "";
        token = "";
        feedback = "";
        source = name;
        pending = action;
        if (!dvr.send(action, fields))
            pending = "";
    }

    function cancelReview() {
        token = "";
        feedback = "";
    }

    Component.onCompleted: dvr.problem = ""
    Connections {
        target: form.dvr
        function onPathChosen(purpose, path) {
            if ((purpose === "metadataOpen" || purpose === "metadataExport") && path)
                file.text = path;
        }
        function onCompleted(action, success) {
            if (!form.pending || form.pending !== action)
                return;
            form.pending = "";
            if (!success)
                return;
            if (action === "metadataPreview") {
                const fresh = form.metadata.preview?.token;
                if (fresh && fresh !== form.previousToken) {
                    form.token = fresh;
                    expiry.restart();
                } else {
                    form.feedback = "Preview unavailable. Choose a backup again.";
                }
            } else {
                form.feedback = form.metadata.message || "";
            }
        }
    }
    Timer {
        id: expiry
        interval: 300000
        onTriggered: {
            if (form.token) {
                form.token = "";
                form.feedback = "Preview expired. Choose the backup again.";
            }
        }
    }
    component Note: LabelText {
        width: parent.width
        wrapMode: Text.Wrap
        color: "#c4d5e2"
        px: 20
    }
    component Button: ActionKey {
        framed: true
        px: 19
        opacity: enabled ? 1 : 0.5
        enabled: !form.dvr.busy
    }

    Note {
        id: description
        text: "Changes to schedules, storage settings, recordings, clips and bookmarks are backed up automatically. Keep them private because they contain file paths and stream addresses. Audio files are excluded."
    }
    Row {
        id: columns
        y: description.height + 22
        width: parent.width
        spacing: 38
        Column {
            width: 510
            spacing: 10
            Row {
                width: parent.width
                LabelText {
                    width: parent.width - backup.width
                    height: backup.height
                    text: "Local backups"
                    bold: true
                }
                Button {
                    id: backup
                    objectName: "metadataBackup"
                    enabled: form.writable && !form.dvr.busy
                    text: "Back up now"
                    onClicked: form.request("metadataBackup", {})
                }
            }
            Note {
                px: 18
                text: "Up to " + (form.metadata.keep || 8) + " verified snapshots, newest first"
            }
            Note { visible: !form.backups.length; text: "No verified snapshots found." }
            Repeater {
                model: form.backups
                Row {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property string date: Qt.formatDateTime(new Date(modelData.createdAt), "MMM d, yyyy · HH:mm:ss")
                    height: 48
                    width: parent.width
                    Column {
                        width: parent.width - previewKey.width
                        LabelText { text: row.date; px: 20 }
                        Note {
                            px: 17
                            text: row.modelData.reason + "  ·  " + Math.ceil(row.modelData.bytes / 1024) + " KiB"
                        }
                    }
                    Button {
                        id: previewKey
                        objectName: "metadataSnapshot" + row.index
                        text: "Preview"
                        hint: "Preview " + row.date
                        enabled: form.idle
                        onClicked: form.request("metadataPreview", {id: row.modelData.id}, row.date)
                    }
                }
            }
        }
        Rectangle { width: 1; height: 534; color: "#45ffffff" }
        Column {
            width: parent.width - x
            spacing: 18
            visible: !form.review
            LabelText { text: "Backup file"; height: 48; bold: true }
            RecordField {
                id: file
                width: parent.width
                fieldName: "metadataPath"
                caption: "Full path to a JSON file"
                placeholder: "Enter a path or browse below"
                enabled: !form.dvr.busy
                onTextChanged: {
                    form.cancelReview();
                    form.dvr.problem = "";
                }
            }
            Note {
                objectName: "metadataStatus"
                visible: !!text
                maximumLineCount: 3
                color: form.warning ? "#ffccaa" : app.mint
                text: form.pending ? "Working…" : form.warning || (form.token && !form.review
                    ? "The library changed. Preview the backup again." : form.feedback)
            }
            Row {
                spacing: 12
                Button {
                    text: "Open file…"
                    onClicked: form.dvr.choosePath("metadataOpen", file.text)
                }
                Button {
                    text: "Save as…"
                    enabled: form.writable && !form.dvr.busy
                    onClicked: form.dvr.choosePath("metadataExport", file.text)
                }
            }
            Row {
                spacing: 12
                Button {
                    objectName: "metadataPreview"
                    text: "Preview file"
                    enabled: form.idle && !!file.text.trim()
                    onClicked: form.request("metadataPreview", {path: file.text.trim()}, file.text.trim())
                }
                Button {
                    objectName: "metadataExport"
                    text: "Export to new file"
                    enabled: form.writable && !form.dvr.busy && !!file.text.trim()
                    onClicked: form.request("metadataExport", {path: file.text.trim()})
                }
            }
            Note { text: "Export requires a new filename. Existing files stay untouched." }
            LabelText { text: "Before restoring"; bold: true; px: 22 }
            Note {
                text: "Preview a local snapshot or a trusted file first. Restoring replaces settings and schedules. All restored schedules are paused for review."
            }
            Note { text: "Newer recordings, clips and bookmarks stay in the library. Restoring never deletes audio." }
        }
        Column {
            width: parent.width - x
            spacing: 14
            visible: !!form.review
            LabelText { text: "Restore preview"; bold: true; height: 48; color: app.mint }
            Note { text: form.source; maximumLineCount: 2; elide: Text.ElideMiddle }
            Note {
                objectName: "metadataCounts"
                text: !form.review ? "" : form.review.schedules + " schedules  ·  " + form.review.recordings
                    + " recordings\n" + (form.review.clips || 0) + " clips  ·  " + (form.review.bookmarks || 0) + " bookmarks"
            }
            Note {
                visible: !!form.review?.legacyIndex
                color: "#ffccaa"
                text: "Legacy index without a checksum. Only restore a file you trust."
            }
            Note {
                text: form.review?.recoveringCorruptIndex
                    ? "The current index is damaged. Only entries in the backup can be recovered."
                    : (form.review?.retainedNewer ?? 0) + " newer recordings or clips retained. Current bookmarks and edits are kept."
            }
            Note {
                text: "Restoring replaces settings and schedules. Audio files stay untouched."
            }
            Note {
                bold: true
                text: !form.review ? "" : form.review.schedules + " schedules will be paused  ·  "
                    + form.review.unavailableAudio + " audio files unavailable  ·  " + form.review.availableAudio + " available"
                color: form.review?.unavailableAudio ? "#ffccaa" : app.mint
            }
            Note {
                visible: !!form.warning
                color: "#ffccaa"
                text: form.warning
            }
            Row {
                spacing: 12
                Button {
                    objectName: "metadataCancel"
                    text: "Cancel"
                    onClicked: form.cancelReview()
                }
                Button {
                    objectName: "metadataRestore"
                    text: "Confirm restore"
                    enabled: !!form.review && form.idle
                    fill: app.mint
                    ink: "#11243a"
                    onClicked: form.request("metadataRestore", {token: form.token})
                }
            }
        }
    }
}
