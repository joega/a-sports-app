import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: editor
    title: editing ? "Edit custom station" : "Add a station"
    panelWidth: 760
    panelHeight: 650
    readonly property string key: app.editingStation
    readonly property bool editing: !!key
    readonly property var current: editing ? app.stationStore.entries.find(entry => entry.id === key) : null
    property bool confirmRemove: false
    property string problem: ""

    component Entry: TextField {
        width: parent.width
        height: 52
        color: "white"
        selectByMouse: true
        onTextEdited: editor.problem = ""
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
        spacing: 8
        LabelText { text: "Station name"; px: 20 }
        Entry {
            id: stationName
            objectName: "customName"
            text: editor.current?.name || ""
            placeholderText: "Local radio"
            maximumLength: 70
        }
        Row {
            width: parent.width
            spacing: 16
            Column {
                width: (parent.width - parent.spacing) / 2
                spacing: 8
                LabelText { text: "City (optional)"; px: 20 }
                Entry {
                    id: city
                    objectName: "customCity"
                    text: editor.current?.city || ""
                    maximumLength: 60
                }
            }
            Column {
                width: (parent.width - parent.spacing) / 2
                spacing: 8
                LabelText { text: qsTr("Country (optional)"); px: 20 }
                Entry {
                    id: country
                    objectName: "customCountry"
                    text: editor.current?.country || ""
                }
            }
        }
        LabelText { text: qsTr("Website (optional)"); px: 20 }
        Entry {
            id: website
            objectName: "customWebsite"
            text: editor.current?.website || ""
            placeholderText: "https://…"
        }
        LabelText { text: "Direct stream URL"; px: 20 }
        Entry {
            id: address
            objectName: "customUrl"
            text: editor.editing ? app.stationStore.url(editor.key) : ""
            placeholderText: "https://…"
        }
        LabelText {
            width: parent.width
            height: 78
            wrapMode: Text.Wrap
            px: 20
            color: editor.problem ? "#ffccaa" : "#c4d5e2"
            text: editor.problem || "Use a public MP3, AAC or HLS stream. The address is saved locally in plain text. Don’t include passwords or access tokens."
        }
        Item {
            width: parent.width
            height: 48
            ActionKey {
                text: "Save station"
                objectName: "saveStation"
                framed: true
                fill: app.mint
                ink: "#11243a"
                onClicked: {
                    if (!stationName.text.trim()) {
                        editor.problem = "Enter a station name.";
                        stationName.forceActiveFocus();
                        return;
                    }
                    const id = app.stationStore.store(editor.key, stationName.text, city.text, address.text,
                                                      country.text, website.text);
                    if (!id) {
                        const url = address.text.trim();
                        if (!url || !/^https?:\/\/[^/?#@\s]+(?:[/?][^#\s]*)?$/i.test(url)) {
                            editor.problem = url ? "Use a direct HTTP or HTTPS stream URL without credentials or a # fragment."
                                                 : "Enter a direct stream URL.";
                            address.forceActiveFocus();
                        } else {
                            editor.problem = app.stationStore.error;
                        }
                        return;
                    }
                    const favorite = editor.editing || app.session.favorites.includes(id) || app.session.toggleFavorite(id);
                    app.overlay = "";
                    app.notify(editor.editing ? "Station updated. Retune to use the new stream."
                        : favorite ? "Station saved to Favorites." : "Station saved, but Favorites could not be updated.");
                }
            }
            ActionKey {
                anchors.right: parent.right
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
