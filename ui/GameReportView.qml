import QtQuick
import QtQuick.Controls.Basic

Item {
    id: panel
    required property var report
    required property var game
    required property var teams
    readonly property alias scrollView: list
    readonly property string section: report.section
    readonly property bool box: section === "players"
    readonly property bool stats: section === "stats"
    property string side: "away"
    readonly property var rows: {
        const entries = report.data?.[section] ?? [];
        if (!box)
            return entries;
        const result = [];
        for (const group of entries) {
            if (group.side === side) {
                result.push({heading: true, name: group.group, values: group.headers});
                for (const player of group.rows)
                    result.push(player);
            }
        }
        return result;
    }
    function name(which) {
        return app.session.catalog.teams[teams[which === "away" ? 0 : 1]]?.code
            || (which === "away" ? qsTr("Away") : qsTr("Home"));
    }
    onSectionChanged: list.positionViewAtBeginning()
    onSideChanged: list.positionViewAtBeginning()

    Item {
        id: matchup
        width: parent.width
        height: 78
        Rectangle { width: parent.width; height: 1; color: app.divider }
        LabelText {
            anchors.centerIn: parent
            width: parent.width * 0.28
            text: panel.game.score
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 22
            bold: true
            px: 38
        }
        Repeater {
            model: ["away", "home"]
            ActionKey {
                id: team
                required property string modelData
                required property int index
                objectName: "reportTeam-" + modelData
                x: index ? parent.width - width : 0
                width: parent.width * (panel.box ? 0.35 : 0.25)
                height: 60
                anchors.verticalCenter: parent.verticalCenter
                enabled: panel.box
                readonly property bool selected: panel.box && panel.side === modelData
                fill: selected ? app.accentFill(0x24, "#243ab49e") : "transparent"
                framed: enabled
                Accessible.checked: selected
                hint: panel.box ? qsTr("Show %1 players").arg(panel.name(modelData)) : panel.name(modelData)
                onClicked: panel.side = modelData
                Row {
                    anchors.centerIn: parent
                    spacing: 12
                    TeamMark { width: 44; height: 44; teamId: panel.teams[team.index] }
                    LabelText {
                        text: panel.name(team.modelData)
                        color: team.selected ? app.mint : "white"
                        height: 44
                        px: 25
                        bold: true
                    }
                }
            }
        }
    }

    Item {
        id: status
        y: matchup.height
        width: parent.width
        height: 58
        LabelText {
            objectName: "reportStatus"
            width: parent.width - refresh.width - 20
            height: parent.height
            color: panel.report.failed ? "#ffcf9a" : "#bed0e3"
            px: 19
            text: {
                const at = panel.report.entry?.updated;
                const time = at ? Qt.formatTime(new Date(at), "h:mm:ss AP") : "";
                if (panel.report.failed)
                    return time ? qsTr("Refresh failed · Showing data from %1").arg(time) : qsTr("Game report unavailable");
                if (panel.report.loading || !at)
                    return qsTr("Loading game report…");
                const source = panel.report.game?.venueProvider === "mlb-stats" ? "MLB"
                    : panel.game.league === "NHL" ? "NHL" : "ESPN";
                const description = panel.stats ? qsTr("Team comparison") : panel.box
                    ? qsTr("%1 players").arg(panel.name(panel.side))
                    : panel.game.league === "NHL" ? qsTr("Newest first · Time elapsed in period")
                    : panel.report.game?.venueProvider === "mlb-stats" && panel.section === "plays"
                        ? qsTr("At-bats · Newest first") : qsTr("Newest first");
                return [description, source, qsTr("Updated %1").arg(time)].join("   ·   ");
            }
        }
        ActionKey {
            id: refresh
            objectName: "reportRefresh"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            glyph: "refresh"
            iconSize: 21
            text: panel.report.failed ? qsTr("Retry") : qsTr("Refresh")
            ink: app.mint
            px: 19
            opacity: enabled ? 1 : 0.5
            enabled: panel.report.canRefresh
            onClicked: panel.report.load(true)
        }
    }

    component ReportLine: Loader {
        required property int index
        required property var modelData
        width: list.width - 14
        // The selected tab can change before the previous rows are released.
        // Choose the delegate from the row it actually receives.
        sourceComponent: modelData.values ? playerLine : modelData.label ? statLine : eventLine
    }

    ListView {
        id: list
        objectName: "reportRows"
        anchors.top: status.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: panel.rows
        ScrollBar.vertical: ScrollBar {}
        delegate: ReportLine {}
        LabelText {
            anchors.centerIn: parent
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: "#c4d5e2"
            px: 22
            visible: !list.count && !panel.report.loading
            text: panel.report.failed ? qsTr("The provider couldn’t supply this report. Try again later.")
                : panel.box ? qsTr("No player totals for %1 yet.").arg(panel.name(panel.side))
                : panel.stats ? qsTr("No team statistics reported yet.")
                : panel.section === "scoring" ? qsTr("No scoring events reported yet.") : qsTr("No plays reported yet.")
        }
    }

    component Stripe: Rectangle {
        readonly property ReportLine line: parent as ReportLine
        readonly property var row: line.modelData
        readonly property int position: line.index
        height: 52
        color: position % 2 ? "transparent" : "#0cffffff"
        radius: 7
    }
    Component {
        id: playerLine
        Stripe {
            id: player
            height: row.heading ? 52 : 48
            color: row.heading ? app.accentFill(0x1c, "#1c3ab49e") : position % 2 ? "transparent" : "#09ffffff"
            LabelText {
                x: 15
                width: parent.width * 0.35 - x - 10
                height: parent.height
                text: player.row.name
                bold: player.row.heading === true
                color: bold ? app.mint : "white"
                px: 21
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 17
            }
            Row {
                x: parent.width * 0.35
                width: parent.width - x
                height: parent.height
                Repeater {
                    model: player.row.values
                    LabelText {
                        required property string modelData
                        width: parent.width / player.row.values.length
                        height: parent.height
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: player.row.heading ? app.mint : "white"
                        bold: player.row.heading === true
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 15
                        px: 20
                    }
                }
            }
        }
    }
    Component {
        id: statLine
        Stripe {
            id: stat
            height: Math.max(66, category.height + 24)
            readonly property real away: Number(String(row.away).replace(/%$/, ""))
            readonly property real home: Number(String(row.home).replace(/%$/, ""))
            readonly property real limit: Math.max(away, home)
            Repeater {
                model: [stat.away, stat.home]
                Rectangle {
                    id: track
                    required property int index
                    required property real modelData
                    visible: isFinite(stat.limit) && stat.limit > 0 && stat.away >= 0 && stat.home >= 0
                    x: parent.width * (index ? 0.78 : 0.03)
                    width: parent.width * 0.19
                    height: 4
                    y: parent.height - 10
                    radius: 2
                    color: "#25ffffff"
                    Rectangle {
                        width: track.visible ? parent.width * track.modelData / stat.limit : 0
                        x: track.index ? 0 : parent.width - width
                        height: parent.height
                        radius: 2
                        color: track.index ? app.mint : "#91c5ff"
                    }
                }
            }
            LabelText {
                id: category
                anchors.centerIn: parent
                width: parent.width * 0.48
                text: stat.row.label
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                px: 20
                color: "#c5d6e7"
            }
            Repeater {
                model: [stat.row.away, stat.row.home]
                LabelText {
                    required property string modelData
                    required property int index
                    x: index ? parent.width - width : 0
                    width: parent.width * 0.25
                    height: parent.height - 6
                    text: modelData
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    px: 22
                    bold: true
                }
            }
        }
    }
    Component {
        id: eventLine
        Stripe {
            id: event
            height: Math.max(78, description.height + 30)
            Column {
                x: 15
                width: 134
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                LabelText {
                    text: [event.row.period, event.row.time].filter(Boolean).join("  ")
                    width: parent.width
                    color: "#c5d6e7"
                    px: 18
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 15
                }
                LabelText {
                    text: event.row.side ? panel.name(event.row.side) : ""
                    visible: !!text
                    color: app.mint
                    px: 19
                    bold: true
                }
            }
            LabelText {
                id: description
                x: 157
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - (event.row.score ? 130 : 18)
                text: event.row.text
                px: 21
                wrapMode: Text.Wrap
            }
            LabelText {
                anchors.right: parent.right
                anchors.rightMargin: 16
                height: parent.height
                width: 108
                text: event.row.score
                horizontalAlignment: Text.AlignRight
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 16
                px: 22
                bold: true
            }
        }
    }
}
