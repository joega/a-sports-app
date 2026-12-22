import QtQuick

SportsDialog {
    title: "Settings"
    panelWidth: 906
    panelHeight: 701

    component Group: Column {
        required property string heading
        width: parent.width
        spacing: 4
        LabelText {
            x: 8
            height: 40
            text: parent.heading
            color: app.mint
            bold: true
            px: 21
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
    }
    component Entry: ActionKey {
        id: entry
        required property string caption
        property string value: ""
        property bool link: true
        height: 48
        width: parent.width
        hint: caption + (value ? " · " + value : "")
        LabelText {
            x: 8
            height: parent.height
            width: detail.x - 16
            text: entry.caption
            px: 21
        }
        LabelText {
            id: detail
            anchors.right: parent.right
            anchors.rightMargin: 10
            height: parent.height
            text: entry.value + (entry.link ? "   ›" : "")
            color: entry.link || entry.value === "Off" ? "#c4d5e2" : app.mint
            px: 20
        }
    }

    Row {
        width: parent.width
        spacing: 42
        Column {
            width: (parent.width - parent.spacing) / 2
            spacing: 21
            Group {
                heading: "Appearance"
                Entry {
                    objectName: "backgroundSettings"
                    caption: "Background"
                    value: app.session.treatmentLabel
                    onClicked: app.openSetting("Background")
                }
                Entry {
                    objectName: "settingsPersonalization"
                    caption: qsTr("Personalization")
                    onClicked: app.openSetting("Personalization")
                }
                Entry {
                    objectName: "option0"
                    caption: "High contrast"
                    link: false
                    value: app.highContrast ? "On" : "Off"
                    onClicked: app.session.toggleContrast()
                }
                Entry {
                    objectName: "option1"
                    caption: "Motion"
                    link: false
                    value: app.motion ? "On" : "Off"
                    onClicked: app.session.toggleMotion()
                }
                Entry {
                    objectName: "omarchyAccent"
                    visible: !!app.desktopAccent
                    readonly property bool following: !!app.profile?.settings.omarchyAccent
                    caption: qsTr("Omarchy accent")
                    link: false
                    value: !following ? qsTr("Off") : app.desktopAccent?.available ? qsTr("On") : qsTr("Waiting for theme")
                    onClicked: app.session.save({omarchyAccent: !following})
                }
            }
            Group {
                heading: "Scores & alerts"
                Entry {
                    objectName: "spoilerMode"
                    caption: "Hide all scores"
                    link: false
                    value: app.session.radio.spoilerMode ? "On" : "Off"
                    onClicked: app.session.radio.toggleSpoilerMode()
                }
                Entry {
                    objectName: "settingsTeams"
                    caption: "Teams & leagues"
                    onClicked: app.openSetting("Following")
                }
                Entry {
                    objectName: "dailySettings"
                    caption: "Alerts, ticker & desktop"
                    value: app.daily.snoozed ? "Snoozed" : app.daily.alerts ? "Alerts on" : "Alerts off"
                    onClicked: app.openSetting("Daily")
                }
                Entry {
                    visible: app.liveMode
                    objectName: "openNotifications"
                    caption: qsTr("Notification center")
                    value: String(app.gameAlerts.notices.rows.length)
                    onClicked: app.openSetting("Notifications")
                }
            }
        }
        Column {
            width: (parent.width - parent.spacing) / 2
            spacing: 21
            Group {
                heading: "Audio"
                Entry {
                    objectName: "settingsHealth"
                    caption: qsTr("Station health")
                    value: app.stationHealth.automatic ? qsTr("Auto") : qsTr("Manual")
                    onClicked: app.openSetting("Health")
                }
                Entry {
                    objectName: "settingsPlayback"
                    caption: "Rewind & sleep timer"
                    onClicked: app.openSetting("Playback")
                }
                Entry {
                    objectName: "settingsOutputs"
                    caption: "Output & delay"
                    value: (app.outputs.delayMs / 1000).toFixed(1) + " s"
                    onClicked: app.openSetting("Outputs")
                }
            }
            Group {
                heading: "Recording"
                Entry {
                    objectName: "settingsRecorder"
                    caption: "Recorder, storage & backup"
                    onClicked: {
                        app.dvr.problem = "";
                        app.openSetting("Recorder");
                    }
                }
            }
            Group {
                heading: "Data & support"
                Entry {
                    visible: !!app.migration
                    objectName: "importData"
                    caption: "Import from Sportray & Yakker"
                    onClicked: app.openSetting("Import")
                }
                Entry {
                    objectName: "openShortcuts"
                    caption: "Keyboard shortcuts"
                    value: "F1"
                    onClicked: app.openSetting("Shortcuts")
                }
                Entry {
                    visible: !!app.desktopService
                    objectName: "openDiagnostics"
                    caption: "Diagnostics"
                    onClicked: app.openSetting("Diagnostics")
                }
            }
        }
    }
}
