import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

GlassCard {
    id: panel
    required property bool schedules
    signal listen()
    property bool clips: dvr.service?.savedType === "clip"
    readonly property var dvr: app.dvr
    readonly property string section: schedules ? "Schedules" : clips ? "Clips" : "Recordings"
    readonly property bool shows: !clips && !schedules
    readonly property bool tight: height < 210
    readonly property var entries: {
        if (!schedules)
            return clips ? dvr.clips : (filters.controls?.entries ?? []);
        // A successful skip removes the reservation. Keep the game reachable
        // here so the user can undo it in Record by team.
        const booked = new Set(dvr.schedules.map(row => row.teamGame));
        const skipped = dvr.teams.plans.filter(plan => plan.skipped && !booked.has(plan.key))
            .map(plan => ({id: "skip-" + plan.key, teamGame: plan.key, label: plan.label,
                skipped: true, start: plan.start}));
        return dvr.schedules.concat(skipped);
    }
    objectName: schedules ? "compactPlans" : "compactFiles"
    tint: app.highContrast ? "#f5102030" : "#d411273b"
    radius: app.design.controlRadius + 4
    onSectionChanged: {
        if (list) list.positionViewAtBeginning();
    }

    Row {
        x: 12
        y: 8
        spacing: 6
        Repeater {
            model: panel.schedules ? ["Schedules"] : ["Recordings", "Clips"]
            ActionKey {
                required property string modelData
                objectName: "compact-" + modelData
                text: panel.schedules ? (panel.dvr.available ? qsTr("Plans  ·  %1").arg(panel.entries.length) : qsTr("Recording plans"))
                    : modelData === "Clips" ? qsTr("Clips") : qsTr("Recordings")
                px: 15
                enabled: !panel.schedules
                highlighted: !panel.schedules && panel.section === modelData
                emphatic: highlighted || panel.schedules
                opacity: 1
                Accessible.role: panel.schedules ? Accessible.StaticText : Accessible.PageTab
                Accessible.selected: highlighted
                height: 34
                onClicked: panel.clips = modelData === "Clips"
            }
        }
    }
    ActionKey {
        objectName: "compactManage"
        anchors.right: parent.right
        anchors.rightMargin: app.design.inset
        y: 8
        text: qsTr("Manage")
        hint: qsTr("Open %1 in the full window").arg(panel.section)
        glyph: "expand"
        fill: app.design.surface
        outlined: app.highContrast
        width: implicitWidth + 16
        iconSize: 15
        height: 34
        px: 15
        onClicked: panel.dvr.showLibrary(panel.section)
    }
    Loader {
        id: filters
        readonly property RecordingFilters controls: item as RecordingFilters
        x: 12
        y: 45
        active: panel.shows
        visible: active && panel.dvr.recordings.length > 0
        sourceComponent: RecordingFilters {
            small: true
            recordings: panel.dvr.recordings
            onFilterChanged: if (list) list.positionViewAtBeginning()
        }
    }
    ListView {
        id: list
        objectName: "compactEntries"
        anchors.fill: parent
        anchors.margins: 12
        anchors.topMargin: filters.visible ? (panel.tight ? 77 : 82) : 51
        anchors.bottomMargin: panel.tight ? 42 : 55
        clip: true
        spacing: 5
        model: panel.entries
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: PressKey {
            id: entry
            required property var modelData
            required property int index
            readonly property var show: panel.shows ? modelData : null
            readonly property var row: show ? show.row : modelData
            readonly property bool active: !panel.schedules && row.status === "recording"
            readonly property bool current: !panel.schedules && row.id === panel.dvr.savedId
            readonly property bool canPlay: !panel.schedules && (active ? !!row.growingFrames : !!row.playable)
            objectName: "compactItem-" + row.id
            width: list.width - (list.contentHeight > list.height ? 12 : 0)
            height: panel.schedules ? Math.max(panel.tight ? 64 : 78, lines.height + (panel.tight ? 8 : 16)) : panel.tight ? 50 : 62
            fill: current ? app.design.selected : app.highContrast ? app.design.surface : "#19d7eaff"
            highlighted: current
            outlined: current || app.highContrast
            onVisualFocusChanged: if (visualFocus) {
                list.currentIndex = index;
                list.positionViewAtIndex(index, ListView.Contain);
            }
            Accessible.selected: current
            enabled: !panel.dvr.busy
            hint: [title.text, status.text, detail.text, capture.text, zone.text].filter(Boolean).join(" · ")
            onClicked: {
                if (entry.current)
                    panel.listen();
                else if (entry.active && entry.canPlay) {
                    if (panel.dvr.listenGrowing(row))
                        panel.listen();
                } else if (entry.canPlay) {
                    const args = {id: row.id, kind: panel.clips ? "clip" : "recording"};
                    if (entry.show && entry.show.parts.length > 1)
                        args.positionMs = Math.round(entry.show.position * 1000);
                    if (panel.dvr.send("playSaved", args))
                        panel.listen();
                } else if (panel.schedules) {
                    const target = entry.row;
                    app.switchSize();
                    app.dvr.editSchedule(target);
                } else
                    panel.dvr.showLibrary(panel.section, entry.row.id);
            }
            Loader {
                id: logo
                anchors.verticalCenter: parent.verticalCenter
                x: 9
                width: panel.tight ? 34 : 40
                height: width
                active: !!app.session.catalog.stations[entry.row.stationId]?.art
                    && !(entry.row.skipped && panel.dvr.masked)
                sourceComponent: Artwork {
                    objectName: "compactArtwork-" + entry.row.id
                    stationId: entry.row.stationId
                }
            }
            Column {
                id: lines
                x: logo.active ? logo.x + logo.width + 10 : 12
                width: Math.max(0, parent.width - x - 40)
                anchors.verticalCenter: parent.verticalCenter
                spacing: panel.schedules && panel.tight ? 1 : 3
                Row {
                    width: parent.width
                    spacing: 6
                    LabelText {
                        id: title
                        width: parent.width - (status.visible ? status.width + 6 : 0)
                        text: panel.dvr.masked && entry.row.skipped ? qsTr("Protected game") : panel.dvr.title(entry.row)
                        bold: true
                        color: entry.current ? app.mint : app.design.text
                        px: panel.schedules && panel.tight ? 15 : 16
                    }
                    LabelText {
                        id: status
                        visible: panel.schedules
                        color: entry.row.skipped || !entry.row.enabled || !entry.row.nextStart ? app.design.muted : app.mint
                        bold: true
                        px: app.design.micro
                        text: !panel.schedules ? "" : entry.row.skipped ? qsTr("Skipped")
                            : !entry.row.enabled ? qsTr("Paused") : !entry.row.nextStart ? qsTr("No upcoming capture")
                            : Date.parse(entry.row.nextCaptureStart || entry.row.nextStart) > Date.now() ? qsTr("Next") : qsTr("Started")
                    }
                }
                LabelText {
                    id: detail
                    width: parent.width
                    objectName: "compactProgram-" + entry.row.id
                    color: entry.active ? "#ffa59d" : panel.schedules && !entry.row.skipped && entry.row.enabled
                        && entry.row.nextStart ? app.mint : app.design.muted
                    px: app.design.micro
                    fontSizeMode: panel.schedules ? Text.HorizontalFit : Text.FixedSize
                    minimumPixelSize: 12
                    text: {
                        const row = entry.row;
                        if (row.skipped)
                            return row.start ? Qt.formatDateTime(new Date(row.start), "MMM d HH:mm t") : qsTr("Game time pending");
                        if (panel.schedules)
                            return qsTr("Program  %1").arg(Forms.programText(row));
                        const state = entry.active && !entry.current
                            ? (!entry.canPlay ? qsTr("Recording · Preparing audio") : row.resumePosition
                                ? qsTr("Recording · Resume %1").arg(app.clock(Math.floor(row.resumePosition)))
                                : qsTr("Recording · From beginning"))
                            : entry.current
                            ? (app.session.playing ? qsTr("Playing %1") : qsTr("Paused %1"))
                                .arg(app.clock(Math.floor(app.session.player.positionMs / 1000)))
                            : !entry.canPlay ? qsTr("Unavailable") : entry.show?.state === "played" ? qsTr("Played")
                            : entry.show?.state === "resume" ? qsTr("Continue %1").arg(app.clock(Math.floor(entry.show.position)))
                            : qsTr("Play");
                        const part = entry.show?.parts.length > 1
                            ? qsTr("Part %1").arg(entry.show.parts.indexOf(row) + 1) : "";
                        const date = row.startedAt ? Qt.formatDateTime(new Date(row.startedAt), "MMM d") : "";
                        return [state, part, date, row.stationName !== title.text ? row.stationName : "",
                            row.durationSeconds ? app.clock(Math.floor(row.durationSeconds)) : ""].filter(Boolean).join("  ·  ");
                    }
                }
                LabelText {
                    id: capture
                    objectName: "compactCapture-" + entry.row.id
                    readonly property string range: panel.schedules ? Forms.captureText(entry.row) : ""
                    visible: !!range
                    width: parent.width
                    px: app.design.micro
                    minimumPixelSize: 12
                    fontSizeMode: Text.HorizontalFit
                    color: app.design.muted
                    text: range ? qsTr("Capture  %1").arg(range) : ""
                }
                LabelText {
                    id: zone
                    objectName: "compactZone-" + entry.row.id
                    visible: panel.schedules && !entry.row.skipped
                    width: parent.width
                    px: app.design.micro
                    minimumPixelSize: 12
                    fontSizeMode: Text.HorizontalFit
                    color: app.design.subtle
                    text: panel.schedules ? entry.row.timezone || "" : ""
                }
            }
            Rectangle {
                readonly property real position: entry.current ? app.session.player.positionMs / 1000 : entry.show?.position || 0
                visible: !panel.schedules && position > 0 && !!entry.row.durationSeconds
                x: lines.x
                width: lines.width
                y: entry.height - 4
                height: 2
                color: app.design.divider
                Rectangle {
                    height: parent.height
                    width: parent.width * Math.min(1, parent.position / (entry.row.durationSeconds || 1))
                    color: app.mint
                }
            }
            Glyph {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                name: entry.current ? "bars" : entry.canPlay ? "play" : "right"
                width: 20
                height: width
                ink: app.mint
            }
        }
    }
    Column {
        visible: !list.count
        anchors.centerIn: list
        width: list.width
        spacing: 10
        Glyph {
            visible: list.height >= 114
            width: 26
            height: width
            anchors.horizontalCenter: parent.horizontalCenter
            name: !panel.dvr.available && !panel.dvr.loading ? "alert"
                : panel.schedules ? "clock" : panel.clips ? "clip" : "bars"
            ink: name === "alert" ? "#ffccaa" : app.mint
        }
        LabelText {
            objectName: "compactListStatus"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            px: app.design.caption
            maximumLineCount: Math.max(1, Math.floor(list.height / 20))
            text: !panel.dvr.available ? (panel.dvr.loading
                ? (panel.schedules ? qsTr("Loading schedules…") : panel.dvr.availabilityText)
                : qsTr("Recorder unavailable. Open Manage for help.")) : panel.dvr.error || (panel.schedules ? qsTr("No schedules yet. Open Manage to add one.")
                : panel.clips ? qsTr("No clips saved yet.") : filters.visible && filters.controls?.filtered ? qsTr("No matches. Choose All to see every show.")
                : qsTr("No recordings yet."))
        }
    }
    Rectangle {
        objectName: "compactFooterRule"
        x: 12
        width: parent.width - 2 * x
        y: parent.height - (panel.tight ? 40 : 50)
        height: stage.ruleWidth
        color: app.divider
    }
    PressKey {
        objectName: "compactNow"
        anchors.bottom: parent.bottom
        x: 12
        width: parent.width - 76
        height: panel.tight ? 38 : 48
        hint: qsTr("Back to Listen") + " · " + nowTitle.text
        onClicked: panel.listen()
        Artwork {
            id: nowArtwork
            objectName: "compactNowArtwork"
            anchors.verticalCenter: parent.verticalCenter
            x: 3
            width: panel.tight ? 26 : 32
            height: width
        }
        LabelText {
            id: nowTitle
            x: nowArtwork.x + nowArtwork.width + 10
            width: parent.width - x - 8
            height: parent.height
            px: 15
            bold: true
            text: panel.dvr.saved ? panel.dvr.title(panel.dvr.playingRow) : app.session.station.name
        }
    }
    PlayKey {
        objectName: "compactToggle"
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: panel.tight ? 4 : 6
        height: panel.tight ? 30 : 36
        width: height
        iconSize: panel.tight ? 16 : 19
    }
}
