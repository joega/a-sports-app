import QtQuick

SportsDialog {
    id: editor
    panelWidth: 820
    panelHeight: fields.implicitHeight + 124
    readonly property var dvr: app.dvr
    readonly property var edit: dvr.editState
    readonly property var row: edit.row
    readonly property string action: edit.action
    readonly property bool naming: action === "rename" || action === "bookmark"
    readonly property bool locating: action === "locate"
    readonly property bool deleting: action === "delete"
    readonly property bool valid: action === "rename" ? !!name.text.trim() : !locating || !!path.text.trim()
    property bool pending: false
    title: ({rename: "Rename " + edit.kind, bookmark: "Add bookmark", locate: "Locate audio",
        remove: "Remove library entry?", delete: "Delete audio permanently?"})[action] || ""

    function submit() {
        if (!valid || pending || dvr.busy)
            return;
        const fields = {id: row.id, kind: edit.kind};
        if (naming)
            fields.title = name.text.trim();
        if (locating)
            fields.path = path.text.trim();
        pending = true;
        if (!dvr.send(action, fields))
            pending = false;
    }
    Connections {
        target: editor.dvr
        function onCompleted(action, success) {
            if (!editor.pending || editor.action !== action)
                return;
            editor.pending = false;
            if (success)
                app.overlay = "";
        }
        function onPathChosen(purpose, pathName) {
            if (editor.locating && purpose === "locate" && pathName)
                path.text = pathName;
        }
    }
    Column {
        id: fields
        width: parent.width
        spacing: 18
        LabelText {
            width: parent.width
            text: editor.dvr.title(editor.row)
            bold: true
            px: 25
            color: app.mint
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            color: "#dce5f2"
            px: 20
            text: {
                switch (editor.action) {
                case "delete": return "This permanently deletes the audio file and removes the library entry. It cannot be undone.";
                case "remove": return "This removes the entry from Library. The audio file stays on disk.";
                case "rename": return "Change the title in Library. The filename stays the same.";
                case "bookmark": return "Save the playback position when you press Add bookmark.";
                default: return editor.edit.kind === "clip" ? "Choose the original exported clip. Its audio will be verified."
                    : "Choose the original recording with its original filename. Its audio will be verified.";
                }
            }
        }
        RecordField {
            id: name
            visible: editor.naming
            width: parent.width
            caption: editor.action === "bookmark" ? "Bookmark name" : "Title"
            fieldName: "libraryEditTitle"
            maximumLength: 256
            text: editor.action === "rename" && !editor.dvr.masked ? editor.dvr.title(editor.row) : ""
            placeholder: editor.action === "bookmark" ? "Leave blank to use the playback time"
                : editor.dvr.masked ? "Current title hidden by spoiler protection" : ""
        }
        Row {
            visible: editor.locating
            spacing: 12
            RecordField {
                id: path
                width: 594
                fieldName: "libraryEditPath"
                caption: "Full path to the original audio"
                placeholder: editor.row.filename || "Original .opus file"
            }
            ActionKey {
                anchors.bottom: parent.bottom
                width: 145
                text: "Browse…"
                framed: true
                onClicked: editor.dvr.choosePath("locate", path.text || editor.dvr.settings.folder)
            }
        }
        LabelText {
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 3
            visible: !!text
            text: editor.dvr.error
            color: "#ffccaa"
            px: 20
        }
        Row {
            spacing: 20
            ActionKey {
                objectName: "confirmLibraryEdit"
                text: ({rename: "Save title", bookmark: "Add bookmark", locate: "Reconnect file",
                    remove: "Remove entry", delete: "Delete audio permanently"})[editor.action] || ""
                framed: true
                fill: editor.deleting ? "#ff9898" : app.mint
                ink: "#11243a"
                enabled: editor.valid && !editor.pending && !editor.dvr.busy
                opacity: enabled ? 1 : 0.5
                onClicked: editor.submit()
            }
            ActionKey { text: "Cancel"; onClicked: app.overlay = "" }
        }
    }
}
