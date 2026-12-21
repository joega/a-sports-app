pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Rectangle {
    id: picker
    objectName: "outputPicker"
    color: app.dialogShade
    readonly property var service: app.audioService
    readonly property bool canDiscover: app.liveMode && !service.nullOutput
    readonly property bool hasSonos: service.outputId.startsWith("sonos-") || service.outputDevices.some(d => d.id.startsWith("sonos-"))
    readonly property bool hasCast: service.outputId.startsWith("cast-") || service.outputDevices.some(d => d.id.startsWith("cast-"))
    readonly property bool small: app.compact
    readonly property int rowHeight: small ? 40 : 56
    readonly property int inset: small ? 14 : 26
    readonly property bool busy: service.outputBusy
    Component.onCompleted: {
        closeButton.forceActiveFocus(Qt.TabFocusReason);
        if (!busy)
            service.refreshOutputs();
    }

    component OutputKey: ActionKey {
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    component DiscoveryKey: OutputKey {
        width: (discovery.width - discovery.spacing) / 2
        height: picker.small ? 34 : 44
        px: picker.small ? 15 : 19
        iconSize: picker.small ? 17 : 21
        ink: picker.busy ? "#b1c5d5" : app.mint
        framed: true
    }

    component Choice: AbstractButton {
        id: choice
        required property string deviceId
        required property string deviceName
        readonly property bool selected: picker.service.outputId === deviceId
        readonly property bool cast: deviceId.startsWith("cast-")
        readonly property bool sonos: deviceId.startsWith("sonos-")
        Accessible.name: (cast ? "Google Cast · " : sonos ? "Sonos · " : "") + deviceName
        Accessible.selected: selected
        height: picker.rowHeight
        opacity: picker.busy ? 0.65 : 1
        focusPolicy: Qt.StrongFocus
        hoverEnabled: true
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        background: Rectangle {
            radius: 10
            border.width: choice.visualFocus ? 2 : 0
            border.color: app.mint
            color: choice.down ? "#44ffffff" : choice.selected ? "#303fcfbd" : choice.hovered ? "#22ffffff" : "transparent"
        }
        onClicked: if (!picker.busy) picker.service.selectOutput(deviceId)
        ToolTip.visible: hovered && nameLabel.truncated
        ToolTip.delay: 600
        ToolTip.text: "<span>" + deviceName.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</span>"
        contentItem: Item {
            Glyph {
                visible: choice.cast || choice.sonos
                x: 12
                width: picker.small ? 20 : 24
                height: width
                anchors.verticalCenter: parent.verticalCenter
                name: choice.sonos ? "speaker" : "cast"
                ink: choice.selected ? app.mint : "white"
            }
            LabelText {
                id: nameLabel
                x: choice.cast || choice.sonos ? (picker.small ? 42 : 50) : 12
                height: parent.height
                width: parent.width - x - 42
                text: (choice.sonos ? "Sonos · " : choice.cast ? "Cast · " : "") + choice.deviceName
                color: choice.selected ? app.mint : "white"
                bold: choice.selected
                px: picker.small ? 16 : 22
            }
            Glyph {
                visible: choice.selected
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: picker.small ? 19 : 24
                height: width
                name: "check"
                ink: app.mint
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    Rectangle {
        anchors.centerIn: parent
        width: picker.small ? Math.min(490, parent.width - 20) : 670
        // Fit short lists without hiding the scene. Longer lists scroll
        // between the fixed default row and the Bluetooth instructions.
        height: Math.min(picker.small ? parent.height - 16 : 528,
                         system.y + system.height + Math.max(1, devices.count) * picker.rowHeight
                         + notes.implicitHeight + picker.inset + (picker.small ? 18 : 30))
        color: app.dialogSurface
        radius: picker.small ? 16 : 24
        border.color: "#65ffffff"
        MouseArea { anchors.fill: parent }
        LabelText {
            x: picker.inset
            height: closeButton.height + 2 * closeButton.y
            bold: true
            px: picker.small ? 20 : 30
            text: "Audio output"
        }
        Row {
            id: discovery
            visible: picker.canDiscover
            x: picker.inset
            y: closeButton.height + 2 * closeButton.y
            width: parent.width - 2 * x
            spacing: picker.small ? 8 : 12
            DiscoveryKey {
                objectName: "discoverCast"
                glyph: "cast"
                text: "Find Cast"
                hint: "Find Google Cast devices on this network"
                onClicked: if (!picker.busy) picker.service.discoverCast()
            }
            DiscoveryKey {
                objectName: "discoverSonos"
                glyph: "speaker"
                text: "Find Sonos"
                hint: "Find Sonos rooms and groups on this network"
                onClicked: if (!picker.busy) picker.service.discoverSonos()
            }
        }
        OutputKey {
            id: refreshButton
            objectName: "refreshOutputs"
            anchors.right: closeButton.left
            anchors.rightMargin: 8
            y: closeButton.y
            height: closeButton.height
            px: picker.small ? 15 : 19
            iconSize: picker.small ? 17 : 21
            glyph: "refresh"
            text: picker.busy ? "Working…" : "Refresh"
            hint: "Refresh local audio outputs"
            ink: picker.busy ? "#b1c5d5" : app.mint
            onClicked: if (!picker.busy) picker.service.refreshOutputs()
        }
        OutputKey {
            id: closeButton
            objectName: "closeOutputs"
            anchors.right: parent.right
            anchors.rightMargin: picker.inset
            y: picker.small ? 7 : 16
            height: picker.small ? 36 : 46
            width: height
            iconSize: picker.small ? 18 : 23
            glyph: "close"
            hint: "Close audio outputs"
            onClicked: app.overlay = ""
        }
        Choice {
            id: system
            objectName: "outputDefault"
            deviceName: "System default"
            deviceId: ""
            x: picker.inset
            y: discovery.y + (discovery.visible ? discovery.height + 6 : 0)
            width: parent.width - 2 * x
            KeyNavigation.down: devices.count ? devices : null
        }
        ListView {
            id: devices
            x: system.x
            width: system.width
            anchors.top: system.bottom
            anchors.topMargin: 4
            anchors.bottom: notes.top
            anchors.bottomMargin: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: count > 0
            keyNavigationEnabled: true
            cacheBuffer: 0
            model: picker.service.outputDevices
            onModelChanged: {
                const selected = model.findIndex(device => device.id === picker.service.outputId);
                if (selected >= 0)
                    currentIndex = selected;
            }
            ScrollBar.vertical: ScrollBar {}
            Keys.onUpPressed: event => {
                if (currentIndex <= 0)
                    system.forceActiveFocus(Qt.BacktabFocusReason);
                else
                    event.accepted = false;
            }
            delegate: Choice {
                required property var modelData
                objectName: "outputDevice-" + modelData.id
                deviceName: modelData.name
                deviceId: modelData.id
                width: devices.width - 10
                focusPolicy: Qt.ClickFocus
            }
            LabelText {
                visible: devices.count === 0 && !picker.busy && !app.outputError
                anchors.centerIn: parent
                text: "No other outputs found"
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
            }
        }
        Column {
            id: notes
            x: system.x
            width: system.width
            spacing: picker.small ? 6 : 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: picker.inset
            Rectangle { width: parent.width; height: 1; color: app.divider }
            LabelText {
                id: outputProblem
                visible: text !== ""
                width: parent.width
                color: "#ffd0c9"
                px: picker.small ? 15 : 20
                text: app.outputError || (picker.service.outputId && !picker.busy
                      && !picker.service.outputDevices.some(device => device.id === picker.service.outputId)
                      ? "Selected output unavailable. Try System default." : "")
                wrapMode: Text.Wrap
                maximumLineCount: 3
            }
            LabelText {
                width: parent.width
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
                text: "Pair Bluetooth in system settings, then refresh."
                wrapMode: Text.Wrap
            }
            LabelText {
                visible: (picker.hasSonos || picker.hasCast) && !(picker.small && outputProblem.visible)
                width: parent.width
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
                text: (picker.hasSonos && !picker.service.outputId.startsWith("cast-")
                       ? "Check Sonos volume. Groups play together."
                       : "Keep this computer awake for Cast.")
                      + "\nChoose System default to play on this computer."
                wrapMode: Text.Wrap
            }
        }
    }
}
