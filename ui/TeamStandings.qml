import QtQuick
import QtQuick.Controls.Basic
import "StandingsPresentation.js" as Presentation

Item {
    id: page
    objectName: "teamStandings"
    required property string team
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.standings
    readonly property string league: team.split(":")[0]
    readonly property bool hidden: app.session.radio.standingsHidden(league) || service.masked
    readonly property string requestedLeague: !hidden && service.leagues.includes(league) ? league : ""
    readonly property var table: requestedLeague ? service.table(requestedLeague) : null
    readonly property var group: table?.groups.find(g => g.rows.some(row => row.team.id === team)) ?? null
    readonly property int selectedIndex: group?.rows.findIndex(row => row.team.id === team) ?? -1
    readonly property var columns: Presentation.tableColumns(league, table?.groups ?? [])
    readonly property int metricWidth: Presentation.unitWidth(columns, width * 0.56)

    function load() {
        if (requestedLeague)
            service.load(requestedLeague, false, page);
    }
    onRequestedLeagueChanged: {
        service.release(page);
        Qt.callLater(load);
    }
    Component.onCompleted: Qt.callLater(load)
    Component.onDestruction: service?.release(page)

    LabelText {
        objectName: "teamStandingsStatus"
        width: updated.x - 12
        height: 50
        px: 18
        color: page.table?.stale ? "#ffcf9a" : "#e4efff"
        text: page.hidden ? qsTr("Standings hidden to protect scores in this league.")
            : !page.requestedLeague ? qsTr("Standings are unavailable for this league.")
            : page.table?.message ?? ""
    }
    LabelText {
        id: updated
        anchors.right: refresh.left
        anchors.rightMargin: 14
        height: 50
        px: 17
        color: "#d5e6f7"
        text: page.table?.lastSuccessAt ? qsTr("Updated %1").arg(
            Qt.formatDateTime(new Date(page.table.lastSuccessAt), "MMM d h:mm AP")) : ""
    }
    ActionKey {
        id: refresh
        objectName: "teamStandingsRefresh"
        anchors.right: parent.right
        visible: !!page.table
        enabled: !!page.table?.canRefresh
        opacity: enabled ? 1 : 0.5
        glyph: "refresh"
        px: 19
        text: page.table?.errorCode ? qsTr("Retry") : qsTr("Refresh")
        onClicked: page.service.load(page.requestedLeague, true, page)
    }
    LabelText {
        anchors.centerIn: parent
        visible: !!page.table?.hasData && !page.group
        text: qsTr("This team isn’t listed in the available standings.")
        px: 21
    }

    Rectangle {
        id: heading
        y: 56
        visible: !!page.group
        width: list.width - 14
        height: 44
        radius: 8
        color: "#102c43"
        LabelText {
            objectName: "teamStandingsGroup"
            x: 16
            width: headings.x - x - 8
            height: parent.height
            text: page.group?.label ?? ""
            px: 20
            bold: true
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 16
        }
        Row {
            id: headings
            anchors.right: parent.right
            height: parent.height
            Repeater {
                model: page.columns
                LabelText {
                    required property var modelData
                    width: Math.round(page.metricWidth * (modelData.weight || 1))
                    height: parent.height
                    text: modelData.label
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 15
                    color: app.mint
                    bold: true
                    px: 18
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
    ListView {
        id: list
        objectName: "teamStandingsList"
        visible: !!page.group
        y: heading.y + heading.height + 4
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: page.group?.rows ?? []
        currentIndex: page.selectedIndex
        function revealTeam() {
            if (page.selectedIndex >= 0)
                positionViewAtIndex(page.selectedIndex, ListView.Center);
        }
        onModelChanged: Qt.callLater(revealTeam)
        onCurrentIndexChanged: Qt.callLater(revealTeam)
        delegate: ControlSurface {
            id: row
            required property var modelData
            required property int index
            readonly property string teamId: modelData.team.id
            readonly property bool selected: teamId === page.team
            objectName: "teamStanding-" + teamId
            width: list.width - 14
            height: contextLabel.text ? 64 : Math.max(46, Math.min(60, Math.floor(list.height / Math.max(list.count, 1))))
            radius: 9
            color: selected ? app.accentFill(0x36) : index % 2 ? "#12ffffff" : "transparent"
            outlined: selected
            border.color: app.mint
            LabelText {
                width: 56
                height: parent.height
                horizontalAlignment: Text.AlignHCenter
                text: row.modelData.rank ?? "–"
                color: row.selected ? app.mint : "#cbdcea"
                px: 20
            }
            TeamMark {
                x: 56
                width: parent.height - 10
                height: width
                anchors.verticalCenter: parent.verticalCenter
                teamId: row.teamId
                abbreviation: row.modelData.team.abbreviation ?? ""
            }
            LabelText {
                id: teamLabel
                x: 60 + row.height
                width: metrics.x - x - 8
                height: row.height - contextLabel.height
                text: page.catalog.teams[row.teamId]?.name ?? row.modelData.team.name
                    ?? row.modelData.team.abbreviation ?? row.teamId
                color: row.selected ? app.mint : "#fcfdff"
                bold: row.selected
                px: 21
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 16
            }
            LabelText {
                id: contextLabel
                x: teamLabel.x
                width: teamLabel.width
                anchors.bottom: parent.bottom
                height: text ? 25 : 0
                text: Presentation.context(row.modelData, false)
                color: "#c6d9ec"
                px: 16
            }
            Row {
                id: metrics
                anchors.right: parent.right
                height: parent.height
                Repeater {
                    model: page.columns
                    LabelText {
                        required property var modelData
                        width: Math.round(page.metricWidth * (modelData.weight || 1))
                        height: parent.height
                        text: Presentation.metricValue(row.modelData, modelData.key)
                        horizontalAlignment: Text.AlignHCenter
                        px: 20
                        bold: row.selected || modelData.key === "points"
                    }
                }
            }
        }
    }
}
