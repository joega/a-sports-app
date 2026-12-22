import QtQuick
import QtQuick.Controls.Basic
import "BroadcastStations.js" as Broadcasts

Item {
    id: page
    objectName: "teamRadio"
    required property string team
    readonly property var radio: app.session.radio
    readonly property var catalog: app.session.catalog
    readonly property string saved: radio.teamStations[team] ?? ""
    readonly property string usual: Broadcasts.usualStation(team)
    readonly property var published: radio.listedForTeam(team)
    readonly property var choices: [saved, ...published, usual].filter((id, index, ids) =>
        catalog.stationIds.includes(id) && ids.indexOf(id) === index)
    property bool choosing: false
    onTeamChanged: choosing = false

    LabelText {
        width: page.width - buttons.width - 12
        height: buttons.height
        text: page.choosing ? qsTr("Choose a preferred station") : qsTr("Team stations")
        bold: true
        px: 25
    }
    Row {
        id: buttons
        anchors.right: parent.right
        spacing: 12
        ActionKey {
            objectName: "teamRadioClear"
            visible: !!page.saved && !page.choosing
            text: qsTr("Clear preference")
            px: 20
            onClicked: page.radio.clearStationPreference(page.team, true)
        }
        ActionKey {
            objectName: "teamRadioChoose"
            text: page.choosing ? qsTr("Cancel") : page.saved ? qsTr("Change station") : qsTr("Set preferred station")
            px: 20
            framed: true
            onClicked: page.choosing = !page.choosing
        }
    }
    LabelText {
        y: 54
        width: page.width
        color: "#c4d5e2"
        px: 19
        text: page.choosing ? qsTr("Selecting a station saves it for this team without starting playback.")
            : qsTr("Listen opens the live stream. Online programming may differ from the game broadcast.")
    }
    Loader {
        active: page.choosing
        y: 94
        width: page.width
        height: page.height - y
        sourceComponent: StationList {
            objectName: "teamRadioPicker"
            pairing: true
            selected: page.saved
            onChosen: id => {
                if (page.radio.saveTeamStation(page.team, id))
                    page.choosing = false;
            }
        }
        onLoaded: (item as StationList).focusSearch()
    }
    LabelText {
        anchors.centerIn: parent
        visible: !page.choosing && !page.choices.length
        text: qsTr("No matching station. Choose a preferred station from the directory.")
        px: 21
    }
    ListView {
        id: list
        y: 94
        width: page.width
        height: page.height - y
        clip: true
        visible: !page.choosing
        boundsBehavior: Flickable.StopAtBounds
        model: page.choices
        spacing: 10
        ScrollBar.vertical: ScrollBar {}
        delegate: Rectangle {
            id: row
            required property string modelData
            readonly property bool listed: page.published.includes(modelData)
            readonly property bool failed: page.radio.failed(modelData)
            readonly property string limit: Broadcasts.teamRestriction(page.team, modelData)
            width: list.width - 16
            height: details.height + 32
            radius: 12
            color: "#14ffffff"
            Artwork {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 72
                height: width
                stationId: row.modelData
            }
            Column {
                id: details
                x: 108
                y: 16
                spacing: 3
                width: listen.x - x - 16
                LabelText {
                    objectName: "teamRadioSource-" + row.modelData
                    width: details.width
                    text: [row.modelData === page.saved ? qsTr("Preferred") : "",
                           row.listed ? qsTr("Listed today") : "",
                           row.modelData === page.usual ? (row.listed ? qsTr("Usual station") : qsTr("Usual station · unconfirmed")) : ""]
                          .filter(Boolean).join("   ·   ")
                    color: app.mint
                    px: 18
                }
                LabelText {
                    width: details.width
                    text: page.catalog.stations[row.modelData]?.name ?? ""
                    bold: true
                    px: 24
                }
                LabelText {
                    objectName: "teamRadioHealth-" + row.modelData
                    width: details.width
                    text: [app.stationHealth.label(row.modelData), row.limit].filter(Boolean).join("   ·   ")
                    color: row.failed || row.limit ? "#ffccaa" : "#c4d5e2"
                    wrapMode: Text.Wrap
                    px: 18
                }
            }
            ActionKey {
                id: listen
                objectName: "teamRadioListen-" + row.modelData
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool activeStream: page.radio.canReuse(row.modelData)
                    && app.session.player.state !== "paused"
                enabled: !activeStream
                ink: activeStream ? app.mint : "white"
                text: activeStream ? app.session.player.status : row.failed ? qsTr("Retry") : qsTr("Listen")
                glyph: activeStream ? "" : "play"
                width: activeStream ? 212 : 144
                framed: true
                px: 20
                onClicked: page.radio.listenToStation(row.modelData)
            }
        }
    }
}
