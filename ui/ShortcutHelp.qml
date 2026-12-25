import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: help
    objectName: "shortcutHelp"
    title: "Keyboard shortcuts"
    compactHeader: app.compact
    panelWidth: app.compact ? 452 : 920
    panelHeight: app.compact ? 304 : 910
    readonly property string modifier: Qt.platform.os === "osx" ? "⌘" : "Ctrl+"
    ListView {
        id: list
        // Escape can dismiss this loader while offscreen rows are incubating.
        cacheBuffer: 0
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        ScrollBar.vertical: ScrollBar { policy: app.compact ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }
        snapMode: app.compact ? ListView.SnapToItem : ListView.NoSnap
        model: app.compact ? [
            ["F6", qsTr("Focus tabs / return to control")],
            ["Ctrl+Tab", qsTr("Next tab · add Shift for previous")],
            ["← / →", qsTr("Switch focused tab")],
            ["P / Space", "Play or pause"],
            ["M   ·   ← / →", "Mute   ·   Volume ±5%"],
            ["[ / ]", "Skip 30 seconds"],
            ["← / →", qsTr("Focused timeline · skip 30 seconds")],
            ["Page Up / Down", qsTr("Focused timeline · skip one minute")],
            ["Home / End", qsTr("Focused timeline · start or end")],
            ["Ctrl+← / →", "Previous / next station"],
            ["G / R", "Go live / Retry radio"],
            ["Ctrl+K", "Find a station"],
            ["1–9 / 0", "Select preset 1–9 / 10"],
            ["L", "Last station"],
            ["Alt+↑ / ↓", "Reorder in Favorites"],
            ["Ctrl+E", "Full view"],
            ["Ctrl+Shift+N", "Show Following window"],
            ["Ctrl+Shift+P", "Listen to a pinned game"],
            ["Ctrl+4", "Library"],
            ["Ctrl+R", "Open recording form"],
            ["B", qsTr("Bookmark recording now")],
            ["C", "Clip playing audio"],
            ["Esc", "Dismiss panel"]
        ] : [
            ["Navigation"],
            ["F6", qsTr("Focus the current tab or return to the previous control")],
            ["Ctrl+Tab / Ctrl+Shift+Tab", qsTr("Next / previous tab")],
            ["← / →  ·  Home / End", qsTr("On a tab, move between tabs or jump to either end")],
            ["Space", qsTr("Activate the focused button")],
            ["Ctrl+E", "Switch player size"],
            ["Ctrl+3 / Ctrl+4", "Radio / Library"],
            ["Ctrl+K", "Find a station"],
            ["1–9 / 0", "Select preset 1–9 / 10"],
            ["L", "Last station"],
            ["Alt+↑ / ↓", "Reorder in Favorites"],
            ["Ctrl+F", "Search settings, scores, stations or saved items"],
            ["↓ then ↑ / ↓", "Browse results"],
            ["Enter", "Choose station or play selection"],
            ["F", "Favorite station"],
            ["Scores"],
            ["S / G", "Standings / Calendar from Following or Scores"],
            ["Page Up / Down", "Scroll game details or the open report"],
            ["Ctrl+N", "Open a new scores window"],
            ["Ctrl+Shift+N", "Show Following window"],
            ["Ctrl+Shift+P", "Listen to a pinned game"],
            ["← / →", "Change day from a score row"],
            ["Shift+← / →", "Move between cards in Grid"],
            ["Enter / Space", "Feature a game in List or open Game day in Grid"],
            ["D / W", "Open details / toggle Watch from a score row"],
            ["Shift+Enter", "Listen to a game or return to its radio player"],
            ["Radio, Library and compact"],
            ["P / Space", "Play or pause"],
            ["M   ·   ← / →", "Mute   ·   Volume ±5%"],
            ["[ / ]", "Skip 30 seconds"],
            ["← / →", qsTr("Focused timeline · skip 30 seconds")],
            ["Page Up / Down", qsTr("Focused timeline · skip one minute")],
            ["Home / End", qsTr("Focused timeline · start or end")],
            ["Ctrl+← / →", "Previous / next station"],
            ["G / R", "Go live / Start or retry radio"],
            ["Ctrl+R", "Open recording form"],
            ["B", qsTr("Bookmark recording now")],
            ["Ctrl+B", qsTr("Name a bookmark in a finished recording (full view)")],
            ["C / Ctrl+Shift+C", "Clip radio or trim saved audio"],
            ["Clip editor"],
            ["I / O", "Mark start / end at cursor"],
            ["← / →", "Move cursor or edge by 50 ms"],
            ["Shift+← / →", "Move by one second"],
            ["P / Ctrl+P", "Preview once / loop, then stop"],
            ["Esc", "Dismiss panel"]
        ]
        delegate: Item {
            required property var modelData
            required property int index
            readonly property bool heading: modelData.length === 1
            width: list.width - 18
            height: app.compact ? list.height / 6 : heading && index ? 44 : Math.max(33, description.implicitHeight + 6)
            LabelText {
                width: parent.heading ? parent.width : description.x
                anchors.bottom: parent.bottom
                height: 33
                px: app.compact ? 15 : 20
                bold: true
                color: parent.heading ? app.mint : "white"
                text: parent.modelData[0].replace(/Ctrl\+/g, help.modifier)
            }
            LabelText {
                id: description
                x: app.compact ? 138 : 300
                width: parent.width - x
                height: parent.height
                wrapMode: Text.Wrap
                px: app.compact ? 14 : 20
                color: "#dce5f2"
                text: parent.modelData[1] || ""
            }
        }
    }
}
