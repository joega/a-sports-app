import QtQuick

Item {
    id: compact
    readonly property alias activePlayer: player
    property string tab: "Listen"
    onVisibleChanged: if (!visible) tab = "Listen"
    readonly property int currentTab: tabKeys.model.indexOf(tab)
    function selectTab(index, reason = Qt.TabFocusReason) {
        const next = (index + tabKeys.count) % tabKeys.count;
        tab = tabKeys.model[next];
        tabKeys.itemAt(next).forceActiveFocus(reason);
    }
    // Main scales smaller windows to at least 480 × 320 logical pixels.
    // Share each extra pixel between the station, skyline and controls.
    readonly property real expansion: Math.max(0, Math.min(1, (height - 320) / 160))
    readonly property real reminderY: 52 + inset
    readonly property bool listening: tab === "Listen"
    // Keep the station and transport together even in a full-height tile.
    readonly property real listenWidth: Math.min(width, 560)
    readonly property real inset: Math.max(0, Math.floor((height - 540) / 2))
    readonly property var station: app.radioStation
    readonly property bool saved: app.dvr.saved
    readonly property bool favorite: app.session.favorites.includes(app.session.stationId)
    readonly property bool demo: !app.liveMode && !app.sampleMode

    Shortcut {
        sequence: "Ctrl+4"
        enabled: compact.visible && app.liveMode && !app.overlay
        onActivated: compact.selectTab(tabKeys.model.indexOf("Library"))
    }
    Connections {
        target: app
        function onFocusStationSearch() { compact.tab = "Listen"; }
    }
    MouseArea {
        anchors.fill: parent
        onPressed: app.startSystemMove()
        onDoubleClicked: app.togglePlayerSize()
    }
    // A compositor can give the mini player an entire tile. Keep the
    // controls in one place when switching tabs and leave the skyline visible.
    ControlSurface {
        visible: compact.inset >= 16 || compact.width - width >= 32
        anchors.horizontalCenter: parent.horizontalCenter
        y: compact.inset
        width: compact.listenWidth
        height: parent.height - 2 * y
        radius: app.design.panelRadius
        color: app.highContrast ? app.design.dialog : "#8c0b1c30"
        border.color: app.design.divider
    }
    Item {
        id: header
        objectName: "compactHeader"
        anchors.horizontalCenter: parent.horizontalCenter
        y: compact.inset
        width: compact.listenWidth
        height: 50
        Row {
            id: tabs
            Accessible.role: Accessible.PageTabList
            Accessible.name: qsTr("Compact navigation")
            // The pin action and a recording indicator can both appear while
            // listening. Absorb the extra width in the tab insets.
            readonly property bool tight: tools.x - x < 280
            x: 13
            y: 10
            spacing: 3
            Repeater {
                id: tabKeys
                model: app.liveMode ? ["Listen", "Library", "Schedules"] : ["Listen"]
                NavigationTab {
                    required property int index
                    pageIndex: index
                    required property string modelData
                    objectName: "compact" + modelData
                    width: implicitWidth + (tabs.tight ? 5 : 12)
                    height: 32
                    dot: modelData === "Library" && app.dvr.activeCount > 0
                    highlighted: compact.tab === modelData
                    selectedFill: app.design.selected
                    outlined: highlighted && app.highContrast
                    text: modelData
                    px: tabs.tight ? app.design.micro : 15
                    onClicked: compact.tab = modelData
                }
            }
            LabelText {
                visible: !app.liveMode
                height: 31
                px: app.design.micro
                text: app.sampleMode ? qsTr("Local sample") : qsTr("Preview")
            }
        }
        Row {
            id: tools
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 9
            spacing: 4
            Loader {
                active: app.liveMode && app.session.catalog.scorePins.length > 0
                visible: active
                sourceComponent: ActionKey {
                    objectName: "compactPinnedRadio"
                    width: 32
                    height: width
                    iconSize: 17
                    glyph: "pinned"
                    ink: app.mint
                    hint: qsTr("Pinned games  ·  Ctrl+Shift+P")
                    onClicked: app.openPinnedRadio()
                }
            }
            IconKey {
                objectName: "compactFollowing"
                visible: app.liveMode
                width: 34
                height: width
                iconSize: 18
                glyph: "window"
                ink: app.followingWindow ? app.mint : "white"
                enabled: !!app.followingWindow || app.scoreWindows.length < 3
                opacity: enabled ? 1 : 0.45
                hint: enabled ? qsTr("Show Following window  ·  Ctrl+Shift+N")
                              : qsTr("Close a scores window to open Following")
                onClicked: app.showFollowingWindow()
            }
            OutputButton { width: 34; iconSize: 18 }
            IconKey {
                width: 34
                height: width
                iconSize: 18
                glyph: "expand"
                hint: qsTr("Full window")
                objectName: "restore"
                onClicked: app.togglePlayerSize()
            }
            IconKey {
                width: 34
                height: width
                iconSize: 18
                glyph: "close"
                hint: qsTr("Close")
                onClicked: app.close()
            }
        }
    }

    Item {
        id: identity
        visible: compact.listening && !app.compactReminder
        anchors.horizontalCenter: parent.horizontalCenter
        width: compact.listenWidth - 44
        // Expanded presets split the gap on either side of their row.
        readonly property real space: player.y - compact.inset - 52 - 12 - (presets.visible ? presets.height : 0)
        readonly property bool tight: height < 74
        readonly property real actionGrowth: Math.max(0, Math.min(1, (height - 52) / 18))
        height: Math.min(75 + 23 * compact.expansion, space)
        readonly property real expansion: Math.max(0, (height - 75) / 23)
        y: 52 + compact.inset + (space - height) * 0.32
        // Keep text and favorite controls readable over a bright skyline.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: compact.listenWidth
            y: -22
            height: parent.height + 46
            gradient: Gradient {
                GradientStop { position: 0; color: "#00081324" }
                GradientStop { position: 0.22; color: app.highContrast ? app.design.photoLabelShade : "#48081324" }
                GradientStop { position: 0.78; color: app.highContrast ? app.design.photoLabelShade : "#62081324" }
                GradientStop { position: 1; color: "#00081324" }
            }
        }
        PressKey {
            objectName: "compactStations"
            width: heart.visible ? actions.x - 8 : parent.width
            height: parent.height
            enabled: !app.sampleMode
            // The local sample has no station picker. Keep its artwork and
            // title at full contrast even when the action is unavailable.
            opacity: 1
            hint: (compact.saved ? qsTr("Open this item in the full Library") : qsTr("Change station"))
                + (title.truncated ? " · " + title.text : "")
            onClicked: {
                if (compact.saved)
                    app.dvr.showLibrary(app.dvr.service.savedType === "clip" ? "Clips" : "Recordings", app.dvr.savedId);
                else if (compact.demo)
                    app.session.stepStation(1);
                else
                    app.openStationSearch();
            }
            Artwork {
                id: logo
                objectName: "compactStationLogo"
                decodeWidth: 98
                sample: app.sampleMode
                width: parent.height
                height: width
            }
            Column {
                id: details
                x: logo.width + 14
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                spacing: identity.tight ? 1 : 2 + 3 * identity.expansion
                Loader {
                    id: gameLink
                    active: !identity.tight && !compact.saved && !!app.session.radio.contextGame
                    visible: active
                    sourceComponent: ActionKey {
                        objectName: "compactGameDay"
                        height: 17 + 3 * identity.expansion
                        width: Math.min(implicitWidth, details.width)
                        px: 13 + 2 * identity.expansion
                        ink: app.mint
                        fill: "#ad10263c"
                        text: app.session.radio.contextLabel + "  ›"
                        hint: qsTr("Open Game day for %1").arg(app.session.radio.contextLabel)
                        onClicked: app.session.radio.openContext()
                    }
                }
                LabelText {
                    visible: !identity.tight && !gameLink.visible
                    width: parent.width
                    text: {
                        if (compact.saved) {
                            const kind = app.dvr.chasing ? qsTr("Behind live") : app.dvr.service.savedType === "clip" ? qsTr("Saved clip") : qsTr("Saved recording");
                            const name = app.dvr.playingRow?.stationName;
                            return [kind, name === title.text ? compact.station?.call : name].filter(Boolean).join("   ·   ");
                        }
                        return app.sampleMode ? qsTr("Local audio")
                            : [compact.station?.call, compact.station?.city?.split(",")[0]].filter(Boolean).join("   ·   ");
                    }
                    px: app.design.micro + (app.design.caption - app.design.micro) * identity.expansion
                    color: app.design.text
                    shadow: true
                }
                LabelText {
                    id: title
                    objectName: "compactTitle"
                    width: parent.width
                    text: compact.saved ? app.dvr.title(app.dvr.playingRow)
                        : app.sampleMode ? "Ballpark" : compact.station?.name ?? ""
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                    prominent: true
                    px: identity.tight ? app.design.lead : 25 + identity.expansion
                    shadow: true
                }
                Row {
                    spacing: 6
                    LabelText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: compact.saved ? qsTr("Open in Library") : app.sampleMode ? qsTr("Sample playback")
                            : compact.demo ? qsTr("Next station") : qsTr("Change station")
                        px: 15
                        color: app.mint
                        shadow: true
                        bold: true
                    }
                    Glyph {
                        visible: !app.sampleMode
                        name: compact.saved ? "expand" : "down"
                        width: 14
                        height: width
                        ink: app.mint
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    LastStation {}
                }
            }
        }
        ControlSurface {
            visible: heart.visible && toggle.visible
            anchors.fill: actions
            color: app.highContrast ? app.design.field : "#66102032"
            border.color: app.design.divider
        }
        Column {
            id: actions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            IconKey {
                id: heart
                visible: !compact.saved && !app.sampleMode
                objectName: "compactFavorite"
                Accessible.role: Accessible.CheckBox
                Accessible.checked: compact.favorite
                anchors.horizontalCenter: parent.horizontalCenter
                width: toggle.visible ? toggle.width : 40
                height: 26 + 14 * identity.actionGrowth
                glyph: compact.favorite ? "heart" : "outline"
                ink: compact.favorite ? app.mint : "white"
                hint: compact.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                iconSize: 19 + 3 * identity.actionGrowth
                onClicked: app.session.toggleFavorite(app.session.stationId)
            }
            Loader {
                id: toggle
                active: app.liveMode && !compact.saved && app.session.presets.length > 0
                visible: active
                sourceComponent: ActionKey {
                    objectName: "compactPresets"
                    height: 26 + 4 * identity.actionGrowth
                    text: qsTr("Presets")
                    px: app.design.micro
                    highlighted: presets.visible
                    outlined: app.highContrast
                    width: implicitWidth + 8
                    fill: highlighted ? app.design.selected : "transparent"
                    Accessible.checked: presets.visible
                    hint: presets.visible ? qsTr("Hide presets") : qsTr("Show favorite stations in preset order")
                    onClicked: app.session.presetsExpanded = !app.session.presetsExpanded
                }
            }
        }
    }
    Loader {
        id: presets
        active: toggle.visible && app.session.presetsExpanded
        visible: active
        sourceComponent: StationPresets { objectName: "stationPresets" }
        anchors.horizontalCenter: parent.horizontalCenter
        width: compact.listenWidth - 26
        // Preserve both 26 px station actions and the two 6 px gaps.
        height: Math.min(48, player.y - compact.inset - 52 - 52 - 12)
        y: (identity.y + identity.height + player.y - height) / 2
    }
    CompactPlayer {
        id: player
        objectName: "compactPlayer"
        visible: compact.listening
        anchors.horizontalCenter: parent.horizontalCenter
        width: compact.listenWidth - 26
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12 + compact.inset
        expansion: compact.expansion
    }
    Loader {
        active: !compact.listening
        anchors.horizontalCenter: parent.horizontalCenter
        width: compact.listenWidth - 24
        anchors.top: header.bottom
        anchors.topMargin: 4
        anchors.bottom: parent.bottom
        anchors.bottomMargin: compact.inset + 12
        sourceComponent: CompactLibrary {
            schedules: compact.tab === "Schedules"
            // The activating row is about to be destroyed. Give keyboard
            // users an immediate path back to the other tabs.
            onListen: compact.selectTab(0, app.activeFocusItem?.visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
        }
    }
    MouseArea {
        width: 14
        height: 14
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeFDiagCursor
        onPressed: app.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
    }
}
