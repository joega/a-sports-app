import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

GlassCard {
    id: panel
    required property bool schedules
    signal listen()
    property bool clips: false
    readonly property var dvr: app.dvr
    readonly property string section: schedules ? "Schedules" : clips ? "Clips" : "Recordings"
    readonly property var entries: schedules ? dvr.schedules : clips ? dvr.clips : dvr.recordings
    objectName: schedules ? "compactPlans" : "compactFiles"
    tint: app.highContrast ? "#f5102030" : "#d411273b"
    radius: 16
    onSectionChanged: if (list) list.positionViewAtBeginning()

    Row {
        x: 12
        y: 8
        spacing: 6
        Repeater {
            model: panel.schedules ? ["Schedules"] : ["Recordings", "Clips"]
            ActionKey {
                required property string modelData
                objectName: "compact-" + modelData
                text: modelData
                px: 15
                enabled: !panel.schedules
                ink: panel.section === text ? app.mint : "white"
                height: 34
                onClicked: panel.clips = text === "Clips"
            }
        }
    }
    ActionKey {
        objectName: "compactManage"
        anchors.right: parent.right
        anchors.rightMargin: 13
        y: 8
        text: qsTr("Manage")
        hint: qsTr("Open %1 in the full window").arg(panel.section)
        glyph: "expand"
        framed: true
        iconSize: 15
        height: 33
        px: 15
        onClicked: panel.dvr.showLibrary(panel.section)
    }
    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: 12
        anchors.topMargin: 51
        anchors.bottomMargin: 55
        clip: true
        spacing: 5
        model: panel.entries
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: ActionKey {
            id: entry
            required property var modelData
            readonly property var row: modelData
            readonly property bool active: !panel.schedules && row.status === "recording"
            readonly property bool current: !panel.schedules && row.id === panel.dvr.savedId
            readonly property bool canPlay: !panel.schedules && !active && !!row.playable
            objectName: "compactItem-" + row.id
            width: list.width - 12
            height: 62
            fill: "#16ffffff"
            enabled: !panel.dvr.busy
            hint: [title.text, detail.text].join(" · ")
            onClicked: {
                if (entry.current)
                    panel.listen();
                else if (entry.canPlay) {
                    if (panel.dvr.send("playSaved", {id: row.id, kind: panel.clips ? "clip" : "recording"}))
                        panel.listen();
                } else if (panel.schedules) {
                    const target = entry.row;
                    app.switchSize();
                    app.dvr.editSchedule(target);
                } else
                    panel.dvr.showLibrary(panel.section, entry.row.id);
            }
            Column {
                x: 12
                width: parent.width - 56
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LabelText {
                    id: title
                    width: parent.width
                    text: panel.dvr.title(entry.row)
                    bold: true
                    px: 16
                }
                LabelText {
                    id: detail
                    width: parent.width
                    color: entry.active ? "#ffa59d" : "#c8dae9"
                    px: 14
                    text: {
                        const row = entry.row;
                        if (panel.schedules)
                            return (row.enabled ? "" : qsTr("Paused · ")) + Forms.ruleText(row);
                        const state = entry.active ? qsTr("Recording") : entry.current ? qsTr("Selected")
                            : !entry.canPlay ? qsTr("Unavailable") : row.resumePosition ? qsTr("Resume") : qsTr("Play");
                        return [state, row.stationName !== title.text ? row.stationName : "",
                            row.durationSeconds ? app.clock(Math.floor(row.durationSeconds)) : ""].filter(Boolean).join("  ·  ");
                    }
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
    LabelText {
        visible: !list.count
        anchors.centerIn: list
        width: list.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        px: 16
        text: panel.dvr.error || (!panel.dvr.available ? qsTr("Recorder unavailable")
            : panel.schedules ? qsTr("No schedules yet. Open Manage to add one.")
            : panel.clips ? qsTr("No clips saved yet.") : qsTr("No recordings yet."))
    }
    Rectangle { x: 12; width: parent.width - 24; y: parent.height - 50; height: 1; color: app.divider }
    ActionKey {
        objectName: "compactNow"
        anchors.bottom: parent.bottom
        x: 12
        width: parent.width - 76
        height: 48
        hint: qsTr("Back to Listen")
        onClicked: panel.listen()
        LabelText {
            anchors.fill: parent
            px: 15
            text: panel.dvr.saved ? panel.dvr.title(panel.dvr.playingRow) : app.session.station.name
        }
    }
    ActionKey {
        objectName: "compactToggle"
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottom: parent.bottom
        height: 48
        enabled: app.session.player.canToggle
        ink: app.mint
        glyph: app.session.playing ? "pause" : "play"
        hint: app.session.playing ? qsTr("Pause") : qsTr("Play")
        onClicked: app.session.player.togglePlayback()
    }
}
