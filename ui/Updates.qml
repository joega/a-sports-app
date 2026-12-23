import QtQuick

SportsDialog {
    id: panel
    title: qsTr("App updates")
    panelWidth: 748
    panelHeight: content.implicitHeight + 118
    readonly property var updater: app.appUpdater
    readonly property bool managed: updater.installKind === "managed"
    readonly property bool portable: updater.installKind === "portable"
    readonly property bool supported: (managed || portable) && updater.configured
    readonly property bool staged: supported && updater.state === "staged"
    readonly property bool available: supported && updater.state === "available"
    readonly property bool canRestart: managed && staged
    property double clock: Date.now()
    readonly property string blocked: canRestart && clock ? app.updateBlockReason() : ""
    // The ten-minute boundary can pass while this panel stays open.
    Timer {
        interval: 1000
        repeat: true
        running: panel.canRestart && panel.visible
        onTriggered: panel.clock = Date.now()
    }

    component Note: LabelText {
        width: parent.width
        px: 20
        color: "#d2e1ed"
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
    component Button: ActionKey {
        framed: true
        px: 20
        enabled: !panel.updater.busy
        opacity: enabled ? 1 : 0.5
    }

    Column {
        id: content
        width: parent.width
        spacing: 16
        Note {
            bold: true
            px: 24
            color: app.mint
            text: panel.available || panel.staged
                ? qsTr("Installed %1   ·   %2 %3").arg(panel.updater.version)
                    .arg(panel.staged ? qsTr("Downloaded") : qsTr("Available")).arg(panel.updater.availableVersion)
                : qsTr("Installed version %1").arg(panel.updater.version)
        }
        Note {
            objectName: "buildRevision"
            text: qsTr("Source revision %1").arg(panel.updater.revision)
        }
        Note {
            objectName: "updateStatus"
            color: panel.updater.state === "error" ? "#ffb3ae" : "white"
            text: !panel.managed && !panel.portable ? qsTr("Use your package manager to update this installation.")
                : !panel.supported ? qsTr("This build has no trusted update channel. Update checks are unavailable.")
                : panel.updater.message
            visible: !!text
        }
        Note {
            visible: panel.supported && panel.managed && app.dvr.managed
            text: qsTr("The login recorder will keep running. After restarting, use Update Recorder in recording settings to update it separately.")
        }
        Note {
            objectName: "updateBlockReason"
            visible: !!text
            color: "#ffda9e"
            text: panel.blocked
        }
        Flow {
            visible: panel.supported
            width: parent.width
            spacing: 12
            Button {
                objectName: "checkUpdates"
                visible: !panel.staged
                text: panel.updater.state === "checking" ? qsTr("Checking…") : qsTr("Check now")
                onClicked: panel.updater.check()
            }
            Button {
                objectName: "downloadUpdate"
                visible: panel.available || panel.updater.state === "downloading"
                text: panel.available ? qsTr("Download update") : qsTr("Downloading…")
                ink: app.mint
                onClicked: panel.updater.download()
            }
            Button {
                objectName: "openRelease"
                visible: panel.portable && (panel.available || panel.staged)
                text: panel.staged ? qsTr("Show download") : qsTr("View release")
                onClicked: panel.updater.openRelease()
            }
            Button {
                objectName: "restartUpdate"
                visible: panel.canRestart
                enabled: panel.canRestart && !panel.updater.busy && !panel.blocked
                text: qsTr("Restart and install")
                ink: app.mint
                onClicked: {
                    app.session.flushVolume();
                    if (enabled && !app.updateBlockReason())
                        panel.updater.restart();
                }
            }
        }
        Rectangle { visible: panel.supported; width: parent.width; height: 1; color: app.divider }
        Item {
            visible: panel.supported
            width: parent.width
            height: automatic.height
            LabelText {
                text: qsTr("Check daily while the app is open")
                px: 21
                height: parent.height
                width: automatic.x - 12
            }
            Button {
                id: automatic
                objectName: "automaticUpdates"
                anchors.right: parent.right
                width: 94
                text: panel.updater.automatic ? qsTr("On") : qsTr("Off")
                hint: qsTr("Daily update checks · %1").arg(text)
                ink: panel.updater.automatic ? app.mint : "white"
                onClicked: panel.updater.setAutomatic(!panel.updater.automatic)
            }
        }
        Note {
            visible: panel.supported
            text: panel.managed ? qsTr("Daily checks only look for new versions. You choose when to download and restart.")
                                : qsTr("You choose when to download. Install the portable update manually after closing the app.")
        }
    }
}
