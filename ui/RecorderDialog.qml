import QtQuick

SportsDialog {
    id: form
    title: "Recording settings"
    panelWidth: 1010
    panelHeight: settingsColumn.implicitHeight + 128
    readonly property var dvr: app.dvr
    readonly property var snapshot: dvr.state
    readonly property var options: snapshot.options ?? ({})
    readonly property bool linux: Qt.platform.os === "linux"
    readonly property bool reachable: dvr.reachable
    readonly property bool idle: !dvr.busy && !dvr.activeCount && !dvr.saved && !dvr.previewing
    readonly property bool changing: ["enableLogin", "disableLogin", "updateLogin", "retryLogin"].includes(dvr.pending)
    property string confirm: ""
    readonly property string readiness: {
        if (dvr.loading)
            return dvr.availabilityText
        if (!dvr.hasRecorder)
            return dvr.unavailableReason
        if (!dvr.service?.ready)
            return "Audio helper disconnected. Retry to reconnect."
        if (!reachable)
            return dvr.managed ? "Login recorder disconnected. Retry or switch to local recording." : "Cannot open the library. Check folder permissions and retry."
        if (!dvr.available)
            return "Cannot update the recording index. Review a metadata backup."
        const statuses = {
            ready: "Ready for upcoming schedules",
            idle: "No upcoming schedules",
            index: "Review a metadata backup to repair the index",
            history: "Remove unneeded library entries to make room",
            attention: "Check the recording issue below and retry",
            cap: "Raise the storage cap or free space in Library",
            folder: "Choose a writable recording folder in Storage",
            space: "Free disk space or review the storage reserve",
            busy: "All capture slots are in use. Review Storage limits"
        };
        return statuses[snapshot.schedulerReadiness] || "Checking upcoming schedules…";
    }
    readonly property string advice: {
        if (dvr.pending === "updateLogin")
            return "Updating the login recorder. Keep the app open until this finishes."
        if (changing)
            return "Changing the recorder owner. Keep the app open until this finishes."
        if (dvr.problem || snapshot.error)
            return dvr.problem || snapshot.error
        if (!idle)
            return "Finish recording, saved playback or clip editing before switching recorders."
        if (!snapshot.loginSupported)
            return "Login recording requires a Linux systemd user session. Local recording works while the app runs."
        if (snapshot.loginUpdateAvailable)
            return "The login recorder differs from this app. Update it to use this version’s recording features."
        if (dvr.managed)
            return "Schedules continue after you quit. Stay signed in and keep the computer awake."
        return "Local schedules need the app running. Use Keep if busy in Desktop and alerts to stay in the tray."
    }
    component Note: LabelText {
        width: parent.width
        px: 20
        wrapMode: Text.Wrap
        color: "#c4d5e2"
    }
    component Button: ActionKey {
        framed: true
        px: 20
        opacity: enabled ? 1 : 0.5
        enabled: !form.dvr.busy
    }
    component Option: ActionKey {
        required property string key
        required property string label
        readonly property bool selected: form.options[key] ?? false
        objectName: key
        width: parent.width
        height: 48
        hint: label + (selected ? " · On" : " · Off")
        enabled: form.linux && form.reachable && !form.dvr.busy
        opacity: enabled ? 1 : 0.55
        onClicked: form.dvr.send("recorderOptions", {options: Object.assign({}, form.options, {[key]: !selected})})
        LabelText { height: parent.height; px: 22; text: parent.label }
        LabelText {
            anchors.right: parent.right
            height: parent.height
            text: !form.linux ? "Unavailable" : parent.selected ? "On" : "Off"
            color: parent.selected ? app.mint : "#c4d5e2"
            px: 21
            bold: true
        }
    }

    Column {
        id: settingsColumn
        width: parent.width
        spacing: 13
        Row {
            width: parent.width
            spacing: 16
            Column {
                width: parent.width - retry.width - 16 - (updateButton.visible ? updateButton.width + 16 : 0)
                spacing: 6
                LabelText {
                    text: (form.dvr.managed ? "Login recorder" : "Local recorder")
                        + (form.dvr.activeCount ? "  ·  " + form.dvr.activeCount + " recording" : "")
                    bold: true
                }
                Note {
                    objectName: "recorderReadiness"
                    text: form.readiness
                    color: form.dvr.available && ["ready", "idle"].includes(form.snapshot.schedulerReadiness) ? app.mint : "#ffccaa"
                }
            }
            Button {
                id: updateButton
                objectName: "updateLogin"
                text: "Update Recorder…"
                visible: form.dvr.managed && !!form.snapshot.loginUpdateAvailable
                enabled: form.idle && form.snapshot.loginSupported && form.dvr.available
                ink: app.mint
                onClicked: {
                    form.confirm = "updateLogin";
                    cancel.forceActiveFocus(Qt.TabFocusReason);
                }
            }
            Button {
                id: retry
                objectName: "retryRecorder"
                text: !form.reachable ? "Retry" : "Refresh"
                glyph: "refresh"
                enabled: form.dvr.canRefresh
                onClicked: form.dvr.refreshLibrary()
            }
        }
        Note {
            height: 56
            maximumLineCount: 2
            text: form.advice
            color: form.dvr.error ? "#ffccaa" : "#c4d5e2"
        }
        Row {
            spacing: 14
            Button {
                objectName: "changeLogin"
                enabled: form.idle && (form.snapshot.loginSupported || form.dvr.managed) && (form.dvr.available || form.dvr.managed)
                width: 324
                text: form.dvr.managed ? "Switch to local recording…" : "Start recorder at login…"
                onClicked: {
                    form.confirm = form.dvr.managed ? "disableLogin" : "enableLogin";
                    cancel.forceActiveFocus(Qt.TabFocusReason);
                }
            }
            Button {
                objectName: "openMetadata"
                width: 330
                text: "Back up or restore metadata"
                enabled: form.reachable && !form.dvr.busy
                onClicked: app.overlay = "Metadata"
            }
            Button {
                objectName: "recorderStorage"
                width: 264
                text: "Storage settings"
                enabled: form.dvr.available && !form.dvr.busy
                onClicked: app.overlay = "Storage"
            }
        }
        Rectangle { width: parent.width; height: 1; color: "#50ffffff" }
        Column {
            width: parent.width
            visible: !form.confirm
            spacing: 12
            Row {
                spacing: 16
                RecordField {
                    id: duration
                    fieldName: "DefaultRecording"
                    width: 470
                    caption: "Default recording duration in minutes (1–720)"
                    text: String(form.dvr.recordMinutes)
                }
                Button {
                    objectName: "applyDefaultRecording"
                    anchors.bottom: parent.bottom
                    text: "Save default"
                    enabled: /^[0-9]{1,3}$/.test(duration.text) && Number(duration.text) >= 1 && Number(duration.text) <= 720
                    onClicked: {
                        if (app.session.save({recordMinutes: Number(duration.text)}))
                            app.notify("Default recording duration saved.");
                    }
                }
            }
            Button {
                objectName: "openRetention"
                text: qsTr("Review recording cleanup…")
                enabled: form.dvr.available && !form.dvr.busy
                onClicked: {
                    form.dvr.retentionId = "";
                    app.overlay = "Retention";
                }
            }
            Option { key: "sleepProtection"; label: "Prevent sleep during capture" }
            Note {
                text: !form.linux ? "Sleep protection requires Linux with systemd-inhibit."
                    : form.snapshot.sleepProtection === "unavailable" ? "No sleep lock. Check systemd-inhibit and your session permissions. Keep the computer awake."
                    : ({"off": "Off", standby: "Standing by", starting: "Requesting a sleep lock", active: "Sleep lock active"}[form.snapshot.sleepProtection] || "Unavailable")
                      + "  ·  Protection only runs during recording. It cannot wake a sleeping computer."
            }
            Rectangle { width: parent.width; height: 1; color: "#50ffffff" }
            LabelText { text: qsTr("Game catch-up"); bold: true }
            Button {
                objectName: "protectTeamGames"
                text: form.dvr.protectTeamGames ? qsTr("Protect new team bookings · On") : qsTr("Protect new team bookings · Off")
                onClicked: form.dvr.saveCatchUp({protectTeamGames: !form.dvr.protectTeamGames})
            }
            Note { text: qsTr("Hide scores for games booked by a team rule until you reveal them. Existing bookings keep their settings.") }
            LabelText { text: qsTr("Recording notifications"); bold: true }
            Button {
                objectName: "recordingNotifications"
                text: form.dvr.recordingNotifications ? qsTr("In-app recording alerts · On") : qsTr("In-app recording alerts · Off")
                onClicked: form.dvr.setRecordingNotifications(!form.dvr.recordingNotifications)
            }
            Note { text: qsTr("Open a recording or review a problem from the alert while the app is running.") }
            Option { key: "notifyStarts"; label: "When recording starts" }
            Option { key: "notifyOutcomes"; label: "When recording finishes, fails or is missed" }
            Note {
                text: !form.linux ? "System notifications require a Linux desktop with notify-send. In-app alerts work on all platforms."
                    : form.snapshot.notifications === "unavailable" ? "Notifications unavailable. Check notify-send and the desktop notification service."
                    : "These desktop notices are independent of game alerts. They never include titles, station names or scores."
            }
        }
        Column {
            width: parent.width
            visible: !!form.confirm
            spacing: 18
            LabelText { bold: true; text: form.confirm === "updateLogin" ? "Update the login recorder?" : form.confirm === "enableLogin" ? "Start at login?" : "Return to local recording?" }
            Note {
                text: form.confirm === "updateLogin"
                    ? "Restart the idle recorder with this app’s audio helper. Your recordings, schedules and login settings stay in place. If startup fails, the app will try to restore the previous recorder."
                    : form.confirm === "enableLogin"
                    ? "Install a private copy of the audio helper and enable a systemd service for this user and library. It starts now and at login. Existing schedules keep their current settings. Turn off matching schedules in Yakker first."
                    : "Disable the login service and return this library to the app. Future schedules will need A Sports App running. This keeps your recordings and schedules."
            }
            Row {
                spacing: 18
                Button {
                    id: cancel
                    objectName: "cancelLogin"
                    text: "Cancel"
                    onClicked: form.confirm = ""
                }
                Button {
                    objectName: "confirmLogin"
                    text: form.confirm === "updateLogin" ? "Update Recorder" : form.confirm === "enableLogin" ? "Enable login recorder" : "Use local recorder"
                    ink: app.mint
                    enabled: form.confirm === "updateLogin" ? updateButton.visible && updateButton.enabled
                        : form.idle && (form.confirm === "disableLogin") === form.dvr.managed
                    onClicked: {
                        form.dvr.send(form.confirm);
                        form.confirm = "";
                    }
                }
            }
        }
    }
}
