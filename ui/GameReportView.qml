import QtQuick
import QtQuick.Controls.Basic
import "GameReplay.js" as Replay

Item {
    id: panel
    required property var report
    required property var game
    required property var teams
    required property var playback
    property bool showMoments: false
    readonly property bool hasTimes: !!report.data?.chapters?.length || !!report.data?.scoring?.some(row => row.atMs)
        || !!report.data?.plays?.some(row => row.atMs)
    readonly property bool timed: section === "plays" || section === "scoring"
    readonly property bool controls: playback.hasAudio && timed
    function scrollPage(direction) {
        if (list.contentHeight <= list.height)
            return;
        list.cancelFlick();
        const end = list.originY + list.contentHeight - list.height;
        list.contentY = Math.max(list.originY, Math.min(end, list.contentY + direction * list.height * 0.85));
    }
    Shortcut { sequence: "PgUp"; onActivated: panel.scrollPage(-1) }
    Shortcut { sequence: "PgDown"; onActivated: panel.scrollPage(1) }
    readonly property string section: report.section
    readonly property bool box: section === "players"
    readonly property bool stats: section === "stats"
    property string side: "away"
    readonly property var rows: {
        if (showMoments)
            return Replay.moments(playback.parts, report.data, playback.delaySeconds, playback.hidden);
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
    onShowMomentsChanged: list.positionViewAtBeginning()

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
            prominent: true
            px: app.design.display
        }
        Repeater {
            model: ["away", "home"]
            ActionKey {
                id: team
                required property string modelData
                required property int index
                objectName: "reportTeam-" + modelData
                x: index ? parent.width - width : 0
                width: parent.width * 0.35
                height: 60
                anchors.verticalCenter: parent.verticalCenter
                enabled: panel.box
                opacity: 1
                Accessible.role: panel.box ? Accessible.Button : Accessible.StaticText
                readonly property string fullName: app.session.catalog.teams[panel.teams[index]]?.name || panel.name(modelData)
                readonly property bool selected: panel.box && panel.side === modelData
                fill: selected ? app.accentFill(0x24, "#243ab49e") : "transparent"
                framed: enabled
                Accessible.checked: selected
                hint: panel.box ? qsTr("Show %1 players").arg(fullName) : fullName
                onClicked: panel.side = modelData
                Row {
                    anchors.centerIn: parent
                    spacing: 12
                    TeamMark { width: 44; height: 44; teamId: panel.teams[team.index] }
                    LabelText {
                        text: team.fullName
                        width: Math.max(0, Math.min(implicitWidth, team.width - 80))
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 17
                        color: team.selected ? app.mint : app.design.text
                        height: 44
                        px: app.design.lead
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
            width: (delay.visible ? delay.x : refresh.x) - 12
            height: parent.height
            color: panel.report.failed ? "#ffcf9a" : app.design.muted
            px: 19
            text: {
                if (panel.controls && !panel.report.loading) {
                    if (panel.report.failed)
                        return qsTr("Report unavailable · Saved marks still work");
                    if (!panel.hasTimes)
                        return qsTr("No timed plays · Use saved bookmarks");
                    return qsTr("Approximate jumps · Up to 12 s early");
                }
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
        Row {
            id: delay
            visible: panel.controls && panel.hasTimes
            anchors.right: refresh.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            ActionKey {
                objectName: "momentEarlier"
                text: "−"
                hint: qsTr("Reduce the broadcast delay by 5 seconds")
                enabled: panel.playback.delaySeconds > 0
                opacity: enabled ? 1 : 0.45
                onClicked: panel.playback.delaySeconds -= 5
            }
            LabelText {
                objectName: "momentDelay"
                height: 48
                text: qsTr("Radio +%1 s").arg(panel.playback.delaySeconds)
                px: app.design.body
            }
            ActionKey {
                objectName: "momentLater"
                text: "+"
                hint: qsTr("Jump 5 seconds later for a delayed radio call")
                enabled: panel.playback.delaySeconds < 120
                opacity: enabled ? 1 : 0.45
                onClicked: panel.playback.delaySeconds += 5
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
        // Compare only the visible section, once per projection. Provider
        // timestamps and unrelated stats must not rebuild a reader's list.
        property var incoming: panel.rows
        property string displayedKey: ""
        model: []
        onIncomingChanged: {
            const next = incoming;
            const key = JSON.stringify([panel.report.identity, panel.section, panel.side, panel.showMoments]);
            const sameView = displayedKey === key;
            displayedKey = key;
            if (sameView && (model === next || JSON.stringify(model) === JSON.stringify(next)))
                return;

            // An open live timeline grows at the top. Follow the head only
            // there. Elsewhere keep the same play, even for wrapped text.
            const keep = sameView && !atYBeginning && !moving && next.length > 0;
            const index = keep ? indexAt(2, contentY + 1) : -1;
            const anchor = index >= 0 ? itemAtIndex(index) : null;
            const inset = anchor ? contentY - anchor.y : 0;
            let target = index;
            if (anchor && panel.timed && !panel.showMoments) {
                const old = model[index];
                // Return to the newest play if the provider drops the anchor.
                target = next.findIndex(row => row.period === old.period && row.time === old.time
                    && row.side === old.side && row.text === old.text && row.atMs === old.atMs);
            }
            model = next;
            if (target < 0) {
                positionViewAtBeginning();
                return;
            }
            target = Math.min(target, next.length - 1);
            forceLayout();
            positionViewAtIndex(target, ListView.Beginning);
            const current = itemAtIndex(target);
            if (current)
                contentY = Math.max(originY, Math.min(current.y + inset, originY + contentHeight - height));
        }
        ScrollBar.vertical: ScrollBar {}
        delegate: ReportLine {}
        LabelText {
            anchors.centerIn: parent
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: app.design.muted
            px: app.design.lead
            visible: !list.count && !panel.report.loading
            text: panel.showMoments ? qsTr("No matching audio for these events. Press B while listening in Library to save a bookmark.")
                : panel.report.failed ? qsTr("The provider couldn’t supply this report. Try again later.")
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
                color: bold ? app.mint : app.design.text
                px: app.design.action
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
                        color: player.row.heading ? app.mint : app.design.text
                        bold: player.row.heading === true
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 15
                        px: app.design.action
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
                px: app.design.action
                color: app.design.muted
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
                    px: app.design.lead
                    bold: true
                }
            }
        }
    }
    Component {
        id: eventLine
        Stripe {
            id: event
            objectName: "reportEvent-" + position
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: !!event.point
                width: visible ? implicitWidth : 0
                spacing: 6
                ActionKey {
                    objectName: "jumpEvent-" + event.position
                    text: qsTr("Play")
                    glyph: "play"
                    iconSize: 18
                    px: app.design.body
                    framed: true
                    ink: app.mint
                    enabled: panel.playback.dvr.available && !panel.playback.dvr.busy
                    hint: qsTr("Play recording near %1").arg(description.text)
                    onClicked: panel.playback.jump(event.cue, event.point, false)
                }
                ActionKey {
                    objectName: "clipEvent-" + event.position
                    text: qsTr("Clip")
                    px: app.design.body
                    enabled: panel.playback.dvr.available && !panel.playback.dvr.busy
                    hint: qsTr("Edit a clip around %1").arg(description.text)
                    onClicked: panel.playback.jump(event.cue, event.point, true)
                }
            }
            readonly property var cue: row.kind ? row.event : row
            readonly property var point: panel.controls ? (row.point ?? panel.playback.point(cue)) : null
            readonly property bool chapter: row.kind === "chapter"
            readonly property bool scoring: panel.section === "scoring" || row.kind === "score" || !!cue.scoring
            readonly property color teamInk: cue.side === "away" ? "#a7d2ff" : app.mint
            height: Math.max(72, description.height + 26)
            Rectangle {
                width: 4
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - 22
                radius: 2
                color: event.teamInk
                visible: event.scoring
            }
            radius: app.design.gap
            color: chapter ? app.accentFill(0x20, "#203ab49e") : scoring
                ? Qt.alpha(teamInk, app.highContrast ? 0.19 : 0.10) : position % 2 ? "transparent" : "#0cffffff"
            Column {
                x: 15
                width: 134
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                LabelText {
                    text: event.row.kind ? [panel.playback.parts.length > 1 ? qsTr("Pt %1").arg(event.row.index + 1) : "",
                            app.clock(Math.floor(event.row.point.eventMs / 1000))].filter(Boolean).join(" · ")
                        : [event.row.period, event.row.time].filter(Boolean).join("  ")
                    width: parent.width
                    color: app.design.text
                    px: app.design.body
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 15
                }
                LabelText {
                    text: event.chapter ? qsTr("Chapter") : event.row.kind === "mark" ? qsTr("Bookmark")
                        : event.cue.side ? panel.name(event.cue.side) : event.row.kind === "score" ? qsTr("Scoring") : ""
                    visible: !!text
                    color: event.teamInk
                    px: 19
                    bold: true
                }
            }
            LabelText {
                id: description
                x: 157
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, actions.x - x - (event.cue.score ? 116 : 12))
                text: event.row.kind === "mark" && /^\d+:\d\d$/.test(event.row.title)
                    ? qsTr("Saved moment") : event.row.title || event.cue.text || ""
                bold: event.chapter || event.scoring
                px: app.design.action
                wrapMode: Text.Wrap
            }
            Rectangle {
                anchors.right: actions.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 98
                height: 42
                radius: 10
                visible: !!event.cue.score
                color: event.scoring ? Qt.alpha(event.teamInk, 0.12) : "transparent"
                LabelText {
                    anchors.fill: parent
                    anchors.margins: 4
                    color: event.scoring ? event.teamInk : app.design.muted
                    text: event.cue.score || ""
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    px: app.design.lead
                    bold: event.scoring
                }
            }
        }
    }
}
