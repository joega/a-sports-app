import QtQuick

ControlSurface {
    id: strip
    objectName: "onAirNow"
    property bool dense: false
    readonly property var entries: app.liveMode ? app.session.radio.onAir : []
    readonly property bool narrow: width < 1060
    readonly property bool paging: entries.length > 1
    // Follow the same matchup through score refreshes and changes in ranking.
    readonly property string selectedId: app.session.radio.onAirId
    onEntriesChanged: {
        if (entries.length && !entries.some(row => row.id === selectedId))
            app.session.radio.onAirId = entries[0].id;
    }
    readonly property int index: Math.max(0, entries.findIndex(row => row.id === selectedId))
    readonly property var entry: entries[index]
    readonly property var game: entry?.game
    readonly property var feed: entry?.feeds[0]
    readonly property var catalog: app.session.catalog
    readonly property string matchup: game ? [game.a, game.b].map(id =>
        catalog.teams[id]?.code || catalog.teams[id]?.name || id).join(" vs ") : ""
    function move(step) {
        if (paging)
            app.session.radio.onAirId = entries[(index + step + entries.length) % entries.length].id;
    }

    visible: !!entry
    implicitHeight: entry ? (dense ? 60 : 66) : 0
    radius: 12
    color: "#78102a40"
    outlined: app.highContrast

    component AirAction: ActionKey {
        height: 44
        px: strip.narrow ? 18 : 20
        iconSize: 20
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space)
                event.accepted = true;
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onLeftPressed: strip.move(-1)
        Keys.onRightPressed: strip.move(1)
    }

    Column {
        id: heading
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        LabelText {
            text: qsTr("On air now")
            color: app.mint
            bold: true
            px: strip.narrow ? 19 : 22
        }
        LabelText {
            text: strip.paging ? qsTr("%1 of %2").arg(strip.index + 1).arg(strip.entries.length) : ""
            visible: strip.paging
            color: "#cfdfec"
            px: 17
        }
    }
    Row {
        id: marks
        anchors.left: heading.right
        anchors.leftMargin: strip.narrow ? 16 : 30
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        // The Loader can start narrow while the directory gets its width.
        // Decode at the larger of the two sizes once for either layout.
        TeamMark {
            objectName: "onAirAwayMark"
            decodeSize: 46
            teamId: strip.game?.a ?? ""
            width: strip.narrow ? 38 : 46
            height: width
        }
        TeamMark {
            objectName: "onAirHomeMark"
            decodeSize: 46
            teamId: strip.game?.b ?? ""
            width: strip.narrow ? 38 : 46
            height: width
        }
    }
    Column {
        id: teams
        anchors.left: marks.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        // Let wider fonts use spare room without crowding out the station.
        readonly property real available: Math.max(0, actions.x - x - 20)
        width: Math.min(available * 0.55, Math.max(available * 0.42, matchupLabel.implicitWidth))
        LabelText {
            id: matchupLabel
            objectName: "onAirMatchup"
            width: parent.width
            text: strip.matchup
            px: strip.narrow ? 20 : 23
            bold: true
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 16
        }
        LabelText {
            width: parent.width
            text: strip.game ? strip.catalog.leagueName(strip.game.league) : ""
            color: "#cfdfec"
            px: 17
        }
    }
    Column {
        anchors.left: teams.right
        anchors.leftMargin: 10
        anchors.right: actions.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        LabelText {
            objectName: "onAirStation"
            width: parent.width
            text: strip.feed?.name ?? ""
            px: strip.narrow ? 19 : 22
            bold: true
        }
        LabelText {
            objectName: "onAirConfidence"
            width: parent.width
            text: strip.feed ? app.session.radio.confidence(strip.feed) : ""
            color: "#cfdfec"
            px: 17
        }
    }
    Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        AirAction {
            objectName: "onAirListen"
            text: strip.entry?.feeds.length > 1 ? qsTr("Listen (%1)").arg(strip.entry.feeds.length) : qsTr("Listen")
            hint: strip.entry ? qsTr("Listen to %1 · %2\nOnline streams may differ from broadcast listings.").arg(strip.matchup)
                .arg(strip.entry.feeds.map(row => row.name).join(", ")) : ""
            glyph: "play"
            ink: app.mint
            fill: app.accentFill(0x38, "#383ab49e")
            framed: true
            onClicked: if (strip.entry) app.listenOnAir(strip.entry.id)
        }
        AirAction {
            objectName: "onAirGameDay"
            text: qsTr("Game day")
            hint: qsTr("Open Game day for %1").arg(strip.matchup)
            framed: app.highContrast
            width: implicitWidth + (framed ? 0 : 12)
            onClicked: if (strip.entry) app.openOnAirGame(strip.entry.id)
        }
        Loader {
            active: strip.paging
            visible: active
            sourceComponent: Row {
                spacing: actions.spacing
                AirAction {
                    objectName: "onAirPrevious"
                    glyph: "left"
                    hint: qsTr("Previous game on air")
                    onClicked: strip.move(-1)
                }
                AirAction {
                    objectName: "onAirNext"
                    glyph: "right"
                    hint: qsTr("Next game on air")
                    onClicked: strip.move(1)
                }
            }
        }
    }
}
