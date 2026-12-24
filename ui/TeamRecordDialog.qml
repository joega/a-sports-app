import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

SportsDialog {
    id: dialog
    objectName: "teamRecordDialog"
    title: "Record by team"
    panelWidth: 1000
    panelHeight: Math.max(760, content.implicitHeight + 150 + Math.min(3, service.plans.length) * 96)
    readonly property var service: app.dvr.teams
    readonly property var catalog: app.session.catalog
    readonly property var saved: Object.keys(service.rules)
    readonly property var choices: {
        const game = catalog.games[app.dvr.teamGameId];
        const ids = app.dvr.recordingTeam ? [app.dvr.recordingTeam] : game ? [game.a, game.b] : [];
        return Array.from(new Set(ids.concat(saved, catalog.favoriteTeams)));
    }
    readonly property bool ready: app.dvr.available && !app.dvr.busy && !service.busy
    property string selected: ""
    readonly property var rule: service.rules[selected]
    property bool confirming: false
    readonly property string warning: {
        if (!selected)
            return "";
        if (!rule && saved.length >= 16)
            return "Remove a team before adding another. You can record up to 16 teams.";
        if (!Forms.whole(duration.text, 30, 480))
            return "Enter a duration of 30–480 whole minutes.";
        if (!Forms.whole(early.text, 0, 120) || !Forms.whole(extra.text, 0, 120))
            return "Enter 0–120 whole minutes on each side.";
        return "";
    }

    function selectTeam(id) {
        selected = id;
        confirming = false;
        duration.text = String(rule?.durationMinutes ?? 180);
        early.text = String((rule?.preRollSeconds ?? 300) / 60);
        extra.text = String((rule?.postRollSeconds ?? 1800) / 60);
        usual.checked = !!rule?.allowUsual;
        overtime.checked = !!rule?.autoExtend;
    }
    Component.onCompleted: {
        const plan = service.plans.find(p => p.key === app.dvr.teamGameId);
        selectTeam(plan?.teamId && choices.includes(plan.teamId) ? plan.teamId : choices[0] || "");
        if (plan)
            games.positionViewAtIndex(service.plans.indexOf(plan), ListView.Beginning);
    }

    component Note: LabelText {
        width: parent.width
        wrapMode: Text.Wrap
        color: "#c4d5e2"
        px: 18
    }

    Column {
        id: content
        width: parent.width
        spacing: 14
        Note {
            text: app.dvr.managed
                ? "Keep the app open to find games and update times. The login recorder can run saved schedules after Quit while you’re signed in and the computer is awake."
                : "Keep the app open and the computer awake to find games, update times and record broadcasts."
        }
        Row {
            width: parent.width
            spacing: 24
            visible: !!dialog.selected
            ListView {
                id: teams
                objectName: "teamRuleList"
                width: 306
                height: editor.height
                clip: true
                spacing: 5
                model: dialog.choices
                currentIndex: dialog.choices.indexOf(dialog.selected)
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: ActionKey {
                    id: team
                    required property string modelData
                    readonly property bool saved: !!dialog.service.rules[modelData]
                    objectName: "teamRule-" + modelData
                    width: teams.width - 16
                    height: 68
                    framed: dialog.selected === modelData
                    fill: framed ? app.accentFill(0x32, "#323fcfbd") : "transparent"
                    hint: teamName.text + (saved ? " · Recording enabled" : "")
                    onClicked: if (!framed) dialog.selectTeam(modelData)
                    TeamMark {
                        id: mark
                        teamId: team.modelData
                        x: 10
                        width: 42
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Column {
                        x: 64
                        width: parent.width - x - 10
                        anchors.verticalCenter: parent.verticalCenter
                        LabelText {
                            id: teamName
                            width: parent.width
                            px: 19
                            bold: true
                            text: dialog.catalog.teams[team.modelData]?.name || team.modelData
                        }
                        LabelText {
                            width: parent.width
                            px: 16
                            color: team.saved ? app.mint : "#c4d5e2"
                            text: team.modelData.split(":")[0].toUpperCase() + (team.saved ? "   ·   Enabled" : "   ·   Off")
                        }
                    }
                }
            }
            Column {
                id: editor
                width: parent.width - teams.width - parent.spacing
                spacing: 10
                LabelText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    bold: true
                    text: dialog.catalog.teams[dialog.selected]?.name || dialog.selected
                }
                Row {
                    width: parent.width
                    spacing: 12
                    RecordField {
                        id: duration
                        fieldName: "teamDuration"
                        caption: "Duration (min)"
                        width: (parent.width - 24) / 3
                    }
                    RecordField {
                        id: early
                        fieldName: "teamEarly"
                        caption: "Start early (min)"
                        width: duration.width
                    }
                    RecordField {
                        id: extra
                        fieldName: "teamExtra"
                        caption: "Extra time (min)"
                        width: duration.width
                    }
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    ActionKey {
                        id: overtime
                        objectName: "teamOvertime"
                        checkable: true
                        framed: true
                        ink: checked ? app.mint : "white"
                        px: 18
                        text: checked ? qsTr("Auto overtime · On") : qsTr("Auto overtime · Off")
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: checked
                        hint: qsTr("Follow live game status, then record the extra time after the final")
                    }
                    ActionKey {
                        id: usual
                        objectName: "teamUsual"
                        checkable: true
                        framed: true
                        ink: checked ? app.mint : "white"
                        px: 19
                        text: checked ? "Allow usual station   ·   On" : "Allow usual station   ·   Off"
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: checked
                        hint: "Allow the team’s usual station when no broadcast is confirmed"
                    }
                }
                Note {
                    visible: overtime.checked
                    text: qsTr("Keep the app open. Live games can run up to 2 hours longer. Extra time starts at the confirmed final.")
                }
                Note {
                    text: usual.checked ? "Without a published listing or saved choice, the usual station may air a different show."
                        : "Only record a published station or one you’ve saved for the game or team."
                }
                Note {
                    visible: !!text
                    text: dialog.warning
                    color: "#ffccaa"
                }
                Row {
                    spacing: 12
                    ActionKey {
                        objectName: "saveTeamRule"
                        text: dialog.confirming ? "Cancel" : dialog.rule ? "Save changes" : "Record this team"
                        enabled: dialog.confirming || (dialog.ready && !dialog.warning)
                        opacity: enabled ? 1 : 0.5
                        framed: true
                        px: 19
                        fill: app.mint
                        ink: "#10263c"
                        onClicked: {
                            if (dialog.confirming) {
                                dialog.confirming = false;
                                return;
                            }
                            dialog.service.saveRule(dialog.selected, {
                                durationMinutes: Number(duration.text),
                                preRollSeconds: Number(early.text) * 60,
                                postRollSeconds: Number(extra.text) * 60,
                                allowUsual: usual.checked, autoExtend: overtime.checked
                            });
                        }
                    }
                    ActionKey {
                        objectName: "removeTeamRule"
                        text: dialog.confirming ? "Confirm removal" : "Remove team"
                        visible: !!dialog.rule
                        enabled: dialog.ready
                        ink: "#ffccaa"
                        px: 19
                        onClicked: {
                            if (!dialog.confirming)
                                dialog.confirming = true;
                            else if (dialog.service.saveRule(dialog.selected, null))
                                dialog.selectTeam(dialog.choices.includes(dialog.selected) ? dialog.selected : dialog.choices[0] || "");
                        }
                    }
                }
            }
        }
        Note {
            visible: !dialog.selected
            text: "Favorite a team or choose Record by team in game details to get started."
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        LabelText {
            width: parent.width
            text: "All teams   ·   Today and the next six days"
            bold: true
            px: 23
        }
        Note { text: "Existing schedules take priority if recordings conflict." }
        Note {
            objectName: "teamRecordSummary"
            color: dialog.service.problem || !app.dvr.available ? "#ffccaa" : "#c4d5e2"
            text: dialog.service.problem || (!app.dvr.available ? "Recorder unavailable" : dialog.service.summary)
            visible: !!text
        }
    }
    ListView {
        id: games
        objectName: "teamPlanList"
        y: content.height + 12
        width: parent.width
        height: Math.max(0, parent.height - y)
        clip: true
        spacing: 6
        model: dialog.service.plans
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: Rectangle {
            id: plan
            required property var modelData
            readonly property var game: modelData
            width: games.width - 18
            height: Math.max(78, info.height + 20)
            radius: 14
            color: "#2717293f"
            Column {
                id: info
                x: 16
                width: parent.width - 36 - (skip.visible ? skip.width + 12 : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                LabelText {
                    width: parent.width
                    bold: true
                    px: 19
                    text: [plan.game.start ? Qt.formatDateTime(new Date(plan.game.start), "ddd MMM d, HH:mm t") : "Time pending",
                        app.dvr.masked ? "Protected game" : plan.game.label].join("   ·   ")
                }
                Note {
                    objectName: "teamPlan-" + plan.game.key
                    color: plan.game.skipped ? "#c4d5e2" : plan.game.scheduled ? app.mint : "#ffccaa"
                    text: [plan.game.status, dialog.catalog.stations[plan.game.stationId]?.name].filter(Boolean).join("   ·   ")
                }
            }
            ActionKey {
                id: skip
                objectName: "skipTeamGame-" + plan.game.key
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: !!plan.game.canSkip
                enabled: dialog.ready
                framed: true
                px: 18
                text: plan.game.skipped ? "Restore" : "Skip game"
                onClicked: dialog.service.setSkipped(plan.game.key, !plan.game.skipped)
            }
        }
    }
}
