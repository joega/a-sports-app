import QtQuick
import QtQuick.Controls.Basic

Item {
    id: center
    readonly property var journal: app.gameAlerts.notices
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var recordings: new Map(app.dvr.recordings.map(row => [row.id, row]))
    readonly property var labels: ({"game-start": qsTr("Game started"), "game-final": qsTr("Final score"),
        "score-change": qsTr("Score update"), "close-game": qsTr("Close game"), "pregame-reminder": qsTr("Pregame reminder"),
        complete: qsTr("Recording saved"), partial: qsTr("Partial recording"), missed: qsTr("Recording missed"),
        error: qsTr("Recording failed"), missing: qsTr("Recording unavailable")})
    property bool confirming: false
    readonly property string query: search.text.trim().toLowerCase()
    // Search only what the user can currently see, including accessible text.
    readonly property var results: journal.rows.map(row => present(row)).filter(item =>
        !query || (item.title + " " + item.detail).toLowerCase().includes(query))

    function present(row) {
        const stamp = Qt.formatDateTime(new Date(row.at), "MMM d, yyyy · h:mm AP");
        if (row.day) {
            const league = row.id.split(":")[0];
            if (radio.standingsHidden(league))
                return {row, title: qsTr("Protected game alert"), detail: stamp};
            const teams = [row.away, row.home].map(id => catalog.teams[id]?.name || id);
            return {row, title: labels[row.type] + "  ·  " + teams.join(qsTr(" at ")),
                detail: catalog.leagueName(league) + "  ·  " + stamp};
        }
        const recording = recordings.get(row.id);
        const station = recording && catalog.stations[recording.stationId];
        const name = !app.dvr.masked && station && !station.custom ? station.name : "";
        return {row, title: app.dvr.masked ? qsTr("Recording update") : labels[row.type],
            detail: [stamp, name, recording ? "" : qsTr("No longer in Library")].filter(Boolean).join("  ·  ")};
    }
    function open(item) {
        if (!item)
            return;
        const row = item.row;
        if (row.day)
            app.openLiveGame(row.id, row.day, true);
        else if (recordings.has(row.id))
            app.dvr.showLibrary("Recordings", row.id);
        else
            app.dvr.showReliability();
    }

    TextField {
        id: search
        objectName: "notificationSearch"
        width: clear.x - 14
        height: 46
        leftPadding: 14
        font.family: app.typeface
        font.pixelSize: 19
        color: "white"
        placeholderTextColor: "#c4d5e2"
        placeholderText: qsTr("Search notifications")
        Accessible.name: placeholderText
        background: Rectangle {
            color: "#38122131"
            radius: 12
            border.color: search.activeFocus ? app.mint : "#70ffffff"
        }
        onTextChanged: center.confirming = false
        Keys.onDownPressed: if (list.count) list.forceActiveFocus(Qt.TabFocusReason)
        onAccepted: center.open(center.results[0])
    }
    ActionKey {
        id: clear
        objectName: "clearNotifications"
        anchors.right: parent.right
        enabled: center.journal.rows.length > 0 || center.journal.saveFailed
        opacity: enabled ? 1 : 0.5
        framed: true
        px: 19
        text: center.confirming ? qsTr("Confirm clear all") : qsTr("Clear all")
        onClicked: {
            if (!center.confirming) {
                center.confirming = true;
                return;
            }
            center.confirming = false;
            center.journal.clear();
            search.clear();
        }
    }
    LabelText {
        id: status
        width: parent.width
        y: clear.height + 10
        wrapMode: Text.Wrap
        px: 17
        color: center.journal.saveFailed || center.confirming ? "#ffccaa" : "#c4d5e2"
        text: center.confirming ? qsTr("Clear all notifications, including hidden results? Recordings and alert settings will stay.")
            : center.journal.saveFailed ? qsTr("History changes could not be saved. Previous entries may return after restart.")
            : qsTr("The latest 100 game alerts, reminders and recording outcomes stay on this device.")
    }
    ListView {
        id: list
        objectName: "notifications"
        y: status.y + status.height + 12
        width: parent.width
        height: parent.height - y
        clip: true
        activeFocusOnTab: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: center.results
        ScrollBar.vertical: ScrollBar {}
        Keys.onReturnPressed: center.open(center.results[currentIndex])
        Keys.onEnterPressed: center.open(center.results[currentIndex])
        Keys.onUpPressed: if (currentIndex > 0) decrementCurrentIndex(); else search.forceActiveFocus(Qt.TabFocusReason)
        delegate: ActionKey {
            required property var modelData
            width: list.width - 16
            height: 78
            fill: "#3517293f"
            framed: list.activeFocus && ListView.isCurrentItem
            activeFocusOnTab: false
            hint: [modelData.title, modelData.detail, destination.text].join(" · ")
            onClicked: center.open(modelData)
            LabelText {
                x: 16
                y: 10
                width: destination.x - 32
                text: modelData.title
                bold: true
                px: 20
            }
            LabelText {
                x: 16
                y: 42
                width: destination.x - 32
                text: modelData.detail
                px: 17
                color: "#c4d5e2"
            }
            LabelText {
                id: destination
                anchors.right: parent.right
                anchors.rightMargin: 14
                height: parent.height
                color: app.mint
                text: modelData.row.day ? qsTr("Details ›")
                    : center.recordings.has(modelData.row.id) ? qsTr("Library ›") : qsTr("Reliability ›")
                px: 18
            }
        }
    }
    LabelText {
        anchors.centerIn: list
        visible: !list.count
        text: center.query ? qsTr("No matching notifications") : qsTr("No notifications yet")
        px: 23
    }
}
