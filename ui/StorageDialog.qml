import QtQuick
import "RecordForms.js" as Forms

SportsDialog {
    id: form
    panelWidth: 860
    panelHeight: 620
    title: "Recording storage"
    readonly property var dvr: app.dvr
    // Keep edits stable as progress snapshots arrive during an active recording.
    property var settings: ({})
    Component.onCompleted: settings = dvr.settings
    readonly property string problem: Forms.limits(folder.text, cap.text, reserve.text, slots.text)
    property bool saving: false

    Connections {
        target: form.dvr
        function onPathChosen(purpose, path) {
            if (purpose === "folder" && path)
                folder.text = path;
        }
        function onCompleted(action, success) {
            if (action !== "settings" || !form.saving)
                return;
            form.saving = false;
            if (success)
                form.dvr.showLibrary("Recordings");
        }
    }
    Column {
        width: parent.width
        spacing: 18
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            px: 21
            text: Math.ceil(form.dvr.state.usedBytes / Forms.MiB) + " MiB used. Changing the folder affects new recordings only."
        }
        Row {
            spacing: 12
            RecordField {
                id: folder
                width: 638
                fieldName: "storageFolder"
                caption: "Recording folder (absolute path)"
                text: form.settings.folder || ""
            }
            ActionKey {
                anchors.bottom: parent.bottom
                width: 145
                text: "Browse…"
                framed: true
                onClicked: form.dvr.choosePath("folder", folder.text)
            }
        }
        Row {
            spacing: 16
            RecordField {
                id: cap
                fieldName: "storageCap"
                width: 250
                caption: "Library cap (MiB)"
                text: String(Math.ceil(form.settings.storageCapBytes / Forms.MiB))
            }
            RecordField {
                id: reserve
                fieldName: "storageReserve"
                width: 250
                caption: "Keep free (MiB)"
                text: String(Math.ceil(form.settings.freeSpaceReserveBytes / Forms.MiB))
            }
            RecordField {
                id: slots
                fieldName: "storageSlots"
                width: 260
                caption: "Simultaneous recordings"
                text: String(form.settings.concurrency)
            }
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            color: "#c4d5e2"
            px: 20
            text: "Recordings can stop at either space limit. Existing audio stays on disk. Choose 1–3 simultaneous recordings."
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            color: "#ffccaa"
            px: 20
            visible: !!text
            text: form.problem || form.dvr.error
        }
        ActionKey {
            objectName: "saveStorage"
            text: "Save settings"
            enabled: !form.problem && !form.saving && !form.dvr.busy
            opacity: enabled ? 1 : 0.5
            framed: true
            ink: "#11243a"
            fill: app.mint
            onClicked: {
                form.saving = true;
                if (!form.dvr.send("settings", {settings: {
                    folder: folder.text.trim(), storageCapBytes: Number(cap.text) * Forms.MiB,
                    freeSpaceReserveBytes: Number(reserve.text) * Forms.MiB, concurrency: Number(slots.text)
                }}))
                    form.saving = false;
            }
        }
    }
}
