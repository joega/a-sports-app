import QtQuick

SportsDialog {
    id: panel
    title: qsTr("Personalization")
    panelWidth: 864
    panelHeight: options.implicitHeight + 126
    readonly property var prefs: app.profile?.settings ?? {}
    readonly property string startPage: prefs.startPage ?? "following"
    readonly property string launchMode: app.profile?.launchMode ?? "full"
    readonly property bool onTop: app.profile?.compactOnTop ?? false
    readonly property string density: prefs.scoreDensity ?? "standard"
    readonly property bool favoritesFirst: prefs.favoriteOrder ?? false

    component Section: Column {
        required property string caption
        required property string description
        width: parent.width
        spacing: 8
        LabelText {
            width: parent.width
            text: parent.caption
            bold: true
            px: 23
        }
        LabelText {
            width: parent.width
            text: parent.description
            color: "#c4d5e2"
            wrapMode: Text.Wrap
            px: 19
        }
    }
    component Choices: Row {
        id: choices
        required property string setting
        required property string selected
        required property var values
        signal chosen(string value)
        width: parent.width
        spacing: 10
        Repeater {
            model: choices.values
            ActionKey {
                required property var modelData
                readonly property bool current: choices.selected === modelData[0]
                objectName: choices.setting + "-" + modelData[0]
                width: (choices.width + choices.spacing) / choices.values.length - choices.spacing
                height: 50
                px: 20
                text: modelData[1]
                framed: true
                ink: current ? "#10263c" : "white"
                fill: current ? app.mint : "transparent"
                Accessible.role: Accessible.RadioButton
                Accessible.checked: current
                onClicked: if (!current) choices.chosen(modelData[0])
            }
        }
    }

    Column {
        id: options
        width: parent.width
        spacing: 18
        Section {
            caption: qsTr("Launch screen")
            description: qsTr("Choose which page opens in the full window.")
            Choices {
                setting: "startPage"
                selected: panel.startPage
                onChosen: value => app.session.save({startPage: value})
                values: [["following", qsTr("Following")], ["scores", qsTr("Scores")],
                         ["standings", qsTr("Standings")], ["radio", qsTr("Radio")], ["library", qsTr("Library")]]
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        Section {
            caption: qsTr("Score row density")
            description: qsTr("Adjust row spacing in Following, Scores and separate score windows.")
            Choices {
                setting: "scoreDensity"
                selected: panel.density
                onChosen: value => app.session.save({scoreDensity: value})
                values: [["compact", qsTr("Compact")], ["standard", qsTr("Standard")],
                         ["comfortable", qsTr("Comfortable")]]
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        Section {
            caption: qsTr("Favorite teams")
            description: qsTr("Following uses your team order. You can also put favorites first in every Scores window.")
            Row {
                spacing: 12
                width: parent.width
                ActionKey {
                    objectName: "favoriteOrder"
                    width: parent.width - order.width - parent.spacing
                    framed: true
                    px: 20
                    text: panel.favoritesFirst ? qsTr("Favorites first in Scores · On") : qsTr("Favorites first in Scores · Off")
                    Accessible.role: Accessible.CheckBox
                    Accessible.checked: panel.favoritesFirst
                    ink: panel.favoritesFirst ? app.mint : "white"
                    fill: panel.favoritesFirst ? app.accentFill(0x32, "#323fcfbd") : "transparent"
                    onClicked: app.session.save({favoriteOrder: !panel.favoritesFirst})
                }
                ActionKey {
                    id: order
                    objectName: "orderFavorites"
                    text: qsTr("Reorder favorites")
                    framed: true
                    px: 20
                    width: 256
                    onClicked: app.openFavoriteOrder()
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        Section {
            caption: qsTr("Window at launch")
            description: panel.launchMode === "tray"
                ? qsTr("Start in the tray. Open the app again to show the window. Without a tray the window opens automatically.")
                : qsTr("Last view remembers the window size mode. Tray starts without a window.")
            Choices {
                setting: "launchMode"
                selected: panel.launchMode
                onChosen: value => app.saveWindowPreferences(value, panel.onTop)
                values: [["full", qsTr("Full")], ["compact", qsTr("Compact")], ["last", qsTr("Last view")], ["tray", qsTr("Tray")]]
            }
            ActionKey {
                objectName: "compactOnTop"
                framed: true
                width: parent.width
                px: 20
                enabled: app.canStayOnTop
                text: !enabled ? qsTr("Stay on top in compact mode · Managed by Wayland")
                    : panel.onTop ? qsTr("Stay on top in compact mode · On") : qsTr("Stay on top in compact mode · Off")
                Accessible.role: Accessible.CheckBox
                Accessible.checked: enabled && panel.onTop
                ink: !enabled ? "#c4d5e2" : panel.onTop ? app.mint : "white"
                fill: enabled && panel.onTop ? app.accentFill(0x32, "#323fcfbd") : "transparent"
                onClicked: app.saveWindowPreferences(panel.launchMode, !panel.onTop)
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        Row {
            width: parent.width
            spacing: 18
            LabelText {
                width: parent.width - reset.width - parent.spacing
                height: reset.height
                color: "#c4d5e2"
                px: 18
                text: qsTr("Reset keeps your teams and their saved order.")
            }
            ActionKey {
                id: reset
                objectName: "resetPersonalization"
                text: qsTr("Reset to defaults")
                px: 20
                framed: true
                width: 222
                enabled: panel.startPage !== "following" || panel.density !== "standard" || panel.favoritesFirst
                    || panel.launchMode !== "full" || panel.onTop
                opacity: enabled ? 1 : 0.5
                onClicked: {
                    if (app.session.save({startPage: "following", scoreDensity: "standard", favoriteOrder: false}))
                        app.saveWindowPreferences("full", false);
                }
            }
        }
    }
}
