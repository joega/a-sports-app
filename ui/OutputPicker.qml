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
    readonly property bool hasAirplay: service.outputId.startsWith("airplay-") || service.outputDevices.some(d => d.id.startsWith("airplay-"))
    readonly property bool pairing: app.pairingId !== ""
    readonly property bool small: app.compact
    readonly property int rowHeight: small ? 40 : 56
    readonly property int inset: small ? 14 : 26
    readonly property bool busy: app.outputs.busy
    property bool managing: false
    readonly property bool choosing: !pairing && !managing
    // Saved devices remain available as shortcuts even before a scan.
    readonly property var choices: {
        const saved = app.liveMode ? Array.from(app.outputs.saved) : [];
        const ids = new Set(saved.map(device => device.id));
        return saved.concat(service.outputDevices.filter(device => !ids.has(device.id)));
    }
    function focusPicker() {
        pin.clear();
        (pairing ? pin : closeButton).forceActiveFocus(Qt.TabFocusReason);
    }
    onPairingChanged: Qt.callLater(focusPicker)
    Component.onCompleted: {
        focusPicker();
        if (!busy && !pairing)
            service.refreshOutputs();
    }

    component OutputKey: ActionKey {
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    component DiscoveryKey: OutputKey {
        width: (discovery.width - 2 * discovery.spacing) / 3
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
        property bool saved: false
        readonly property bool selected: picker.service.outputId === deviceId
        readonly property bool cast: deviceId.startsWith("cast-")
        readonly property bool sonos: deviceId.startsWith("sonos-")
        readonly property bool airplay: deviceId.startsWith("airplay-")
        readonly property string prefix: airplay ? "AirPlay · " : sonos ? "Sonos · " : cast ? "Cast · " : ""
        Accessible.name: (saved ? "Reconnect saved output " : "") + (cast ? "Google Cast · " : prefix) + deviceName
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
            color: choice.down ? "#44ffffff" : choice.selected ? app.accentFill(0x30, "#303fcfbd") : choice.hovered ? "#22ffffff" : "transparent"
        }
        onClicked: {
            if (!picker.busy) {
                if (saved)
                    app.outputs.reconnect(deviceId);
                else
                    app.outputs.select(deviceId);
            }
        }
        HoverTip {
            active: choice.hovered && nameLabel.truncated
            delay: 600
            label: "<span>" + choice.deviceName.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</span>"
        }
        contentItem: Item {
            Glyph {
                visible: choice.saved || choice.prefix !== ""
                x: 12
                width: picker.small ? 20 : 24
                height: width
                anchors.verticalCenter: parent.verticalCenter
                name: choice.airplay ? "airplay" : choice.sonos ? "speaker" : choice.cast ? "cast" : "headphones"
                ink: choice.selected ? app.mint : "white"
            }
            LabelText {
                id: nameLabel
                x: choice.saved || choice.prefix !== "" ? (picker.small ? 42 : 50) : 12
                height: parent.height
                width: parent.width - x - (choice.saved ? reconnect.width + (choice.selected ? 52 : 22) : 42)
                text: choice.prefix + choice.deviceName
                color: choice.selected ? app.mint : "white"
                bold: choice.selected
                px: picker.small ? 16 : 22
            }
            LabelText {
                id: reconnect
                visible: choice.saved
                anchors.right: parent.right
                anchors.rightMargin: choice.selected ? 40 : 10
                height: parent.height
                objectName: choice.saved ? "reconnectLabel-" + choice.deviceId : ""
                width: Math.ceil(implicitWidth) + 3
                horizontalAlignment: Text.AlignRight
                text: "Saved\nReconnect"
                lineHeight: 1.05
                px: picker.small ? 14 : 18
                color: app.mint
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
        onClicked: app.backFromPanel()
    }
    Rectangle {
        anchors.centerIn: parent
        width: picker.small ? Math.min(490, parent.width - 20) : 670
        // Fit short lists without hiding the scene. Longer lists scroll
        // between the fixed default row and the Bluetooth instructions.
        height: picker.pairing ? pairingForm.y + pairingForm.implicitHeight + picker.inset
              : picker.managing ? settings.y + settings.implicitHeight + picker.inset
              : Math.min(picker.small ? parent.height - 16 : 560,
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
            text: picker.pairing ? "Pair AirPlay" : picker.managing ? "Output & delay" : "Audio output"
        }
        Row {
            id: discovery
            visible: picker.canDiscover && picker.choosing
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
            DiscoveryKey {
                objectName: "discoverAirplay"
                glyph: "airplay"
                text: "Find AirPlay"
                hint: "Find AirPlay receivers on this network"
                onClicked: if (!picker.busy) picker.service.discoverAirplay()
            }
        }
        Column {
            id: pairingForm
            visible: picker.pairing
            x: picker.inset
            y: discovery.y
            width: parent.width - 2 * x
            spacing: picker.small ? 10 : 16
            LabelText {
                width: parent.width
                text: picker.service.outputDevices.find(d => d.id === app.pairingId)?.name ?? ""
                px: picker.small ? 18 : 24
                bold: true
                color: app.mint
            }
            LabelText {
                width: parent.width
                text: "Enter the four-digit code shown on the receiver."
                wrapMode: Text.Wrap
                px: picker.small ? 16 : 21
            }
            Row {
                width: parent.width
                spacing: picker.small ? 10 : 16
                TextField {
                    id: pin
                    objectName: "airplayPin"
                    Accessible.name: "Four-digit AirPlay code"
                    width: parent.width - pairButton.width - cancelButton.width - 2 * parent.spacing
                    height: pairButton.height
                    font.pixelSize: picker.small ? 20 : 26
                    font.letterSpacing: 6
                    horizontalAlignment: TextInput.AlignHCenter
                    color: "white"
                    echoMode: TextInput.Password
                    passwordMaskDelay: 0
                    inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{4}/ }
                    onAccepted: pairButton.clicked()
                    background: Rectangle {
                        radius: 10
                        color: "#32172232"
                        border.color: pin.activeFocus ? app.mint : "#6cffffff"
                    }
                }
                OutputKey {
                    id: pairButton
                    objectName: "pairAirplay"
                    enabled: pin.acceptableInput
                    opacity: enabled ? 1 : 0.5
                    text: "Pair"
                    framed: true
                    ink: app.mint
                    px: picker.small ? 16 : 21
                    height: picker.small ? 40 : 52
                    onClicked: {
                        if (pin.acceptableInput) {
                            picker.service.pairAirplay(app.pairingId, pin.text);
                            pin.clear();
                        }
                    }
                }
                OutputKey {
                    id: cancelButton
                    objectName: "cancelAirplay"
                    text: "Cancel"
                    framed: true
                    px: pairButton.px
                    height: pairButton.height
                    onClicked: {
                        pin.clear();
                        picker.service.pairAirplay(app.pairingId, "");
                    }
                }
            }
        }
        OutputKey {
            id: manageButton
            visible: app.liveMode && picker.choosing
            objectName: "outputSettings"
            anchors.right: refreshButton.left
            anchors.rightMargin: 8
            y: closeButton.y
            height: closeButton.height
            px: refreshButton.px
            iconSize: refreshButton.iconSize
            glyph: "settings"
            text: picker.small ? "Delay" : "Output & delay"
            hint: "Remember this output or adjust live radio delay"
            ink: app.mint
            onClicked: {
                picker.managing = true;
                backButton.forceActiveFocus(Qt.TabFocusReason);
            }
        }
        OutputKey {
            id: backButton
            visible: picker.managing && !picker.pairing
            objectName: "backToOutputs"
            anchors.right: closeButton.left
            anchors.rightMargin: 8
            y: closeButton.y
            height: closeButton.height
            px: refreshButton.px
            iconSize: refreshButton.iconSize
            glyph: "left"
            text: "Outputs"
            ink: app.mint
            onClicked: {
                picker.managing = false;
                manageButton.forceActiveFocus(Qt.TabFocusReason);
            }
        }
        OutputKey {
            id: refreshButton
            visible: picker.choosing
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
            onClicked: app.backFromPanel()
        }
        Column {
            id: settings
            visible: picker.managing && !picker.pairing
            x: picker.inset
            y: discovery.y
            width: parent.width - 2 * x
            spacing: picker.small ? 6 : 14
            readonly property bool persistent: !picker.service.outputId || app.outputs.remembered
            readonly property int detailSize: picker.small ? 15 : 20
            Item {
                width: parent.width
                height: saveButton.height
                LabelText {
                    width: parent.width - (saveButton.visible ? saveButton.width + 12 : 0)
                    height: parent.height
                    text: app.outputs.currentName
                    px: picker.small ? 18 : 24
                    bold: true
                    color: app.mint
                }
                OutputKey {
                    id: saveButton
                    visible: app.outputs.remembered || app.outputs.canRemember
                    objectName: app.outputs.remembered ? "forgetOutput" : "rememberOutput"
                    anchors.right: parent.right
                    height: picker.small ? 36 : 46
                    px: settings.detailSize
                    framed: true
                    enabled: !picker.busy
                    opacity: enabled ? 1 : 0.5
                    text: app.outputs.remembered ? "Forget" : "Remember"
                    onClicked: {
                        if (app.outputs.remembered)
                            app.outputs.forget(picker.service.outputId);
                        else
                            app.outputs.remember();
                    }
                }
            }
            LabelText {
                visible: text !== ""
                width: parent.width
                color: "#c4d5e2"
                px: settings.detailSize
                wrapMode: Text.Wrap
                text: picker.service.outputId.startsWith("airplay-") && !app.outputs.remembered
                    ? "Remember also tries to save AirPlay credentials securely in your system keyring." : ""
            }
            Rectangle { width: parent.width; height: 1; color: app.divider }
            Item {
                width: parent.width
                height: amount.implicitHeight
                LabelText {
                    height: parent.height
                    text: "Live radio delay"
                    px: picker.small ? 17 : 23
                    bold: true
                }
                LabelText {
                    id: amount
                    objectName: "outputDelay"
                    anchors.right: parent.right
                    text: (app.outputs.delayMs / 1000).toFixed(1) + " s"
                    px: picker.small ? 21 : 28
                    color: app.mint
                    bold: true
                }
            }
            Row {
                width: parent.width
                id: steps
                spacing: picker.small ? 6 : 10
                component Step: OutputKey {
                    required property int delta
                    width: (steps.width - 4 * steps.spacing) / 5
                    height: picker.small ? 38 : 48
                    framed: true
                    px: picker.small ? 16 : 20
                    enabled: !picker.busy && (delta > 0 ? app.outputs.delayMs < 30000 : app.outputs.delayMs > 0)
                    opacity: enabled ? 1 : 0.45
                    text: delta ? (delta > 0 ? "+" : "−") + Math.abs(delta) / 1000 + " s" : "Reset"
                    onClicked: app.outputs.setDelay(delta ? Math.min(30000, Math.max(0, app.outputs.delayMs + delta)) : 0)
                }
                Step { objectName: "delayMinusSecond"; delta: -1000 }
                Step { objectName: "delayMinusTenth"; delta: -100 }
                Step { objectName: "delayPlusTenth"; delta: 100 }
                Step { objectName: "delayPlusSecond"; delta: 1000 }
                Step { objectName: "resetDelay"; delta: 0 }
            }
            LabelText {
                width: parent.width
                color: app.outputs.error ? "#ffd0c9" : "#c4d5e2"
                px: settings.detailSize
                wrapMode: Text.Wrap
                maximumLineCount: 3
                text: app.outputs.error || ("Delay radio by up to 30 s to match TV. Library playback is unchanged. "
                      + (settings.persistent ? "Delay saved for this output." : "Delay lasts for this session."))
            }
        }
        Choice {
            id: system
            visible: picker.choosing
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
            visible: picker.choosing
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
            model: picker.choices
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
                id: device
                required property int index
                saved: app.liveMode && index < app.outputs.saved.length
                objectName: (saved ? "reconnectOutput-" : "outputDevice-") + modelData.id
                deviceName: modelData.name
                deviceId: modelData.id
                width: devices.width - 10 - (saved ? forgetButton.width + 6 : 0)
                focusPolicy: Qt.ClickFocus
                KeyNavigation.right: saved ? forgetButton : null
                OutputKey {
                    id: forgetButton
                    visible: device.saved
                    objectName: "forgetOutput-" + device.deviceId
                    anchors.left: parent.right
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: picker.small ? 34 : 44
                    width: picker.small ? 70 : 96
                    px: picker.small ? 14 : 18
                    framed: true
                    ink: "#ffc0b4"
                    text: "Forget"
                    Accessible.name: "Forget " + device.deviceName
                    enabled: !picker.busy
                    KeyNavigation.left: device
                    onClicked: app.outputs.forget(device.deviceId)
                }
            }
            LabelText {
                visible: devices.count === 0 && !picker.busy && !app.outputs.error
                anchors.centerIn: parent
                text: "No other outputs found"
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
            }
        }
        Column {
            id: notes
            visible: picker.choosing
            x: system.x
            width: system.width
            spacing: picker.small ? 6 : 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: picker.inset
            Rectangle { width: parent.width; height: 1; color: app.divider }
            LabelText {
                id: outputProblem
                objectName: "outputProblem"
                visible: text !== ""
                width: parent.width
                color: "#ffd0c9"
                px: picker.small ? 15 : 20
                text: app.outputs.error || (picker.service.outputId && !picker.busy
                      && !picker.service.outputDevices.some(device => device.id === picker.service.outputId)
                      ? (app.outputs.remembered ? "Output unavailable. Reconnect or choose another output."
                                                : "Selected output unavailable. Try System default.") : "")
                wrapMode: Text.Wrap
                maximumLineCount: 3
            }
            LabelText {
                visible: !picker.small || !outputProblem.visible
                width: parent.width
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
                text: "Pair Bluetooth in system settings, then refresh."
                wrapMode: Text.Wrap
            }
            LabelText {
                visible: (picker.hasSonos || picker.hasCast || picker.hasAirplay) && !(picker.small && outputProblem.visible)
                width: parent.width
                color: "#c4d5e2"
                px: picker.small ? 15 : 20
                text: (picker.hasAirplay && !picker.service.outputId.startsWith("cast-")
                       && !picker.service.outputId.startsWith("sonos-")
                       ? "Check AirPlay receiver volume before playing."
                       : picker.hasSonos && !picker.service.outputId.startsWith("cast-")
                       ? "Check Sonos volume. Groups play together."
                       : "Keep this computer awake for Cast.")
                      + "\nChoose System default to play on this computer."
                wrapMode: Text.Wrap
            }
        }
    }
}
