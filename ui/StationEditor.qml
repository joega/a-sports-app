import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: editor
    title: editing ? "Edit custom station" : "Add a station"
    panelWidth: 760
    panelHeight: 610
    readonly property string key: app.editingStation
    readonly property bool editing: !!key
    readonly property var current: app.session.catalog.stations[key]
    property bool confirmRemove: false

    component Entry: TextField {
        width: parent.width
        height: 60
        color: "white"
        selectByMouse: true
        leftPadding: 15
        font.family: app.typeface
        font.pixelSize: 23
        placeholderTextColor: "#a7bdd5"
        background: Rectangle {
            color: "#32172232"
            radius: 12
            border.color: parent.activeFocus ? app.mint : "#6cffffff"
        }
    }
    Column {
        width: parent.width
        spacing: 14
        LabelText { text: "Station name"; px: 20 }
        Entry {
            id: stationName
            objectName: "customName"
            text: editor.current?.name || ""
            placeholderText: "Local radio"
            maximumLength: 70
        }
        LabelText { text: "City (optional)"; px: 20 }
        Entry {
            id: city
            objectName: "customCity"
            text: editor.current?.city === "Custom" ? "" : editor.current?.city || ""
            maximumLength: 60
        }
        LabelText { text: "Direct stream URL"; px: 20 }
        Entry {
            id: address
            objectName: "customUrl"
            text: editor.editing ? app.stationStore.url(editor.key) : ""
            placeholderText: "https://…"
            maximumLength: 2048
        }
        LabelText {
            width: parent.width
            height: 78
            wrapMode: Text.Wrap
            px: 20
            color: app.stationStore.error ? "#ffccaa" : "#c4d5e2"
            text: app.stationStore.error || "Use a public MP3, AAC or HLS stream. The address is saved locally in plain text. Don’t include passwords or access tokens."
        }
        Row {
            spacing: 18
            ActionKey {
                text: "Save station"
                objectName: "saveStation"
                framed: true
                fill: app.mint
                ink: "#11243a"
                onClicked: {
                    const id = app.stationStore.store(editor.key, stationName.text, city.text, address.text);
                    if (!id)
                        return;
                    if (!editor.editing && !app.session.favorites.includes(id))
                        app.session.toggleFavorite(id);
                    app.overlay = "";
                    app.notify(editor.editing ? "Station updated. Retune to use the new stream." : "Station saved to Favorites.");
                }
            }
            ActionKey {
                visible: editor.editing
                objectName: "deleteStation"
                text: editor.confirmRemove ? "Confirm removal" : "Remove"
                ink: "#ffccaa"
                onClicked: {
                    if (!editor.confirmRemove) {
                        editor.confirmRemove = true;
                        return;
                    }
                    if (app.session.removeStation(editor.key))
                        app.overlay = "";
                }
            }
        }
    }
}
