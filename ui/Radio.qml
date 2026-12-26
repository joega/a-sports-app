import QtQuick
import QtQuick.Controls.Basic
import "StationSearch.js" as StationSearch

Item {
    id: radio
    readonly property alias activePlayer: fullPlayer
    readonly property bool shortPage: height < 810
    // Leave two full station targets below the on-air listing at 760 × 560.
    readonly property bool tightListings: app.liveMode && height < 680 && app.session.radio.onAir.length > 0
    readonly property real playerHeight: fullPlayer.idle ? (shortPage ? 112 : 134)
        // Startup and Live only have a status line but no seek track.
        // Preserve the larger area for errors, recovery and the waveform.
        : fullPlayer.statusOnly ? (shortPage ? 136 : 156)
        : Math.min(226, Math.max(tightListings ? 158 : 166, stage.height * 0.196))
    readonly property real stationsHeight: height - heroHeight - playerHeight - stage.panelGap
    readonly property real heroHeight: Math.min(510, Math.max(192, Math.min(stage.height * 0.416 - 82, height - stage.panelGap - 404)))
    readonly property real noticeY: fullPlayer.y
    readonly property var linkedGame: app.dvr.saved ? null : app.session.radio.contextGame
    // At tiled widths, reserve the skyline around the station mark and
    // put the secondary tools in compact, labelled-on-hover controls.
    readonly property bool smallTools: width < 1100
    // The skyline moves as the window is tiled. Keep the shade under the
    // station name and metadata, leaving the artwork and sky clear.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: stage.width
        y: identity.y + stationTitle.y - 28
        height: identity.y + identity.height + 44 - y
        gradient: Gradient {
            GradientStop { position: 0; color: "#00081324" }
            GradientStop { position: 0.30; color: app.design.photoActionShade }
            GradientStop { position: 0.72; color: app.design.photoLabelShade }
            GradientStop { position: 1; color: "#00081324" }
        }
    }
    Loader {
        active: app.liveMode
        width: parent.width
        height: 58
        sourceComponent: Item {
            LastStation {
                y: health.y
                x: health.visible ? health.width + app.design.inset : app.dvr.activeCount ? radio.width * 0.32 + 8 : 0
                height: health.height
                text: radio.smallTools || app.dvr.activeCount ? qsTr("Last") : qsTr("Last station")
            }
            ActionKey {
                id: health
                visible: !app.dvr.activeCount
                y: 16
                objectName: "stationHealth"
                framed: true
                readonly property int count: app.stationHealth.issues.length
                text: radio.smallTools ? (count ? String(count) : "") : hint
                hint: count ? qsTr("Station health · %1").arg(count) : qsTr("Station health")
                height: 42
                iconSize: 22
                ink: count ? "#ffccaa" : "white"
                glyph: "pulse"
                px: 20
                onClicked: app.overlay = "Health"
            }
            Loader {
                active: app.session.catalog.scorePins.length > 0
                anchors.right: options.left
                anchors.rightMargin: app.design.inset
                y: options.y
                height: options.height
                sourceComponent: ActionKey {
                    objectName: "pinnedRadio"
                    iconSize: 21
                    framed: true
                    glyph: "pinned"
                    text: radio.width >= 1160 ? qsTr("Pinned games") : ""
                    hint: qsTr("Pinned games  ·  Ctrl+Shift+P")
                    px: 20
                    onClicked: app.openPinnedRadio()
                }
            }
            ActionKey {
                id: options
                anchors.right: parent.right
                y: 16
                objectName: "playbackOptions"
                framed: true
                text: app.session.sleepUntil ? "Sleep at " + Qt.formatTime(new Date(app.session.sleepUntil), "h:mm AP")
                    : radio.smallTools ? qsTr("Options") : qsTr("Listening options")
                height: 42
                hint: app.session.sleepUntil ? text + " · " + qsTr("Listening options") : qsTr("Listening options")
                glyph: app.session.sleepUntil ? "moon" : "settings"
                iconSize: 22
                px: 20
                onClicked: app.overlay = "Playback"
            }
        }
    }
    Column {
        id: identity
        anchors.horizontalCenter: parent.horizontalCenter
        // Leave room below the metadata before the transport starts.
        y: Math.max(8, (fullPlayer.y - height) * 0.4)
        spacing: radio.heroHeight < 240 ? app.design.gap : 14
        Artwork {
            objectName: "radioStationArtwork"
            sample: app.sampleMode
            readonly property int labelSpace: !radio.shortPage ? 164 : radio.linkedGame ? 136 : 124
            width: Math.min(150, radio.heroHeight - labelSpace, stage.height * 0.13)
            height: width
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Row {
            id: stationTitle
            anchors.horizontalCenter: parent.horizontalCenter
            // Keep the name on the artwork axis. Yield only the room the
            // trailing tools need when a station has a long name.
            anchors.horizontalCenterOffset: Math.min((width - stationName.width) / 2,
                Math.max(0, (radio.width - width) / 2))
            spacing: app.design.gap
            LabelText {
                id: stationName
                objectName: "radioStationName"
                text: app.dvr.saved ? app.dvr.title(app.dvr.playingRow) : app.sampleMode ? "Ballpark" : app.session.station.name
                width: app.liveMode ? Math.min(implicitWidth, radio.width - (site.visible ? 130 : 80)) : implicitWidth
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 26
                px: radio.shortPage ? app.design.display : app.design.headline
                prominent: true
                shadow: true
            }
            IconKey {
                anchors.verticalCenter: parent.verticalCenter
                visible: !app.sampleMode && !app.dvr.saved
                readonly property bool favorite: app.session.favorites.includes(app.session.stationId)
                glyph: favorite ? "heart" : "outline"
                iconSize: radio.shortPage ? 29 : 34
                ink: favorite ? app.mint : app.design.text
                Accessible.role: Accessible.CheckBox
                Accessible.checked: favorite
                hint: favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                onClicked: app.session.toggleFavorite(app.session.stationId)
            }
            IconKey {
                id: site
                objectName: "stationWebsite"
                readonly property string address: app.liveMode && !app.dvr.saved ? app.session.station?.website || "" : ""
                visible: !!address
                anchors.verticalCenter: parent.verticalCenter
                glyph: "external"
                iconSize: 23
                ink: app.design.muted
                hint: qsTr("Open station website in your browser") + "  ·  " + address.split(/[?#]/)[0]
                onClicked: {
                    if (address && !Qt.openUrlExternally(address))
                        app.notify(qsTr("Could not open the browser."))
                }
            }
        }
        Loader {
            active: !!radio.linkedGame
            visible: active
            anchors.horizontalCenter: parent.horizontalCenter
            height: 40
            sourceComponent: ActionKey {
                objectName: "pairedMatchup"
                fill: "#ce10263c"
                framed: true
                px: 22
                iconSize: 20
                ink: app.mint
                glyph: radio.linkedGame?.masked ? "hide" : "pulse"
                text: {
                    const game = radio.linkedGame;
                    if (!game)
                        return "";
                    return app.session.radio.contextLabel + "   ·   " + (game.masked ? qsTr("Score protected")
                        : app.session.radio.linkedGame ? qsTr("Game day") : qsTr("Listed broadcast"));
                }
                hint: qsTr("Open Game day for %1").arg(app.session.radio.contextLabel)
                onClicked: app.session.radio.openContext()
            }
        }
        LabelText {
            visible: !radio.linkedGame
            objectName: "programTitle"
            width: Math.min(implicitWidth, radio.width - 30)
            readonly property string program: app.liveMode && !app.session.radio.spoilerMode && !app.session.radio.protectedGames.length
                && app.session.player.delay < 2 ? app.audioService.metadata : ""
            text: {
                if (app.dvr.saved)
                    return [fullPlayer.savedKind, app.dvr.playingRow?.stationName].filter(Boolean).join("   ·   ");
                if (app.sampleMode)
                    return app.session.player.silent ? "Local sample   ·   Silent output" : "Local audio sample   ·   MP3 loop";
                const station = app.session.station;
                return program || station.call + "   ·   " + (station.custom && station.location || station.city);
            }
            px: app.design.section
            color: app.design.muted
            anchors.horizontalCenter: parent.horizontalCenter
            shadow: true
        }
    }
    Player {
        id: fullPlayer
        objectName: "radioPlayer"
        mode: "full"
        y: parent.heroHeight
        width: parent.width
        height: parent.playerHeight
    }
    Loader {
        anchors.bottom: parent.bottom
        width: parent.width
        height: radio.stationsHeight
        sourceComponent: app.liveMode ? liveDirectory : previewDirectory
    }
    Component { id: previewDirectory; PreviewDirectory {} }
    Component {
        id: liveDirectory
        GlassCard {
            objectName: "radioDirectory"
            readonly property int inset: radio.tightListings ? 10 : 14
            Loader {
                id: onAir
                active: app.session.radio.onAir.length > 0
                sourceComponent: OnAirNow { dense: radio.tightListings }
                x: parent.inset
                y: parent.inset
                width: parent.width - 2 * x
            }
            StationList {
                anchors.fill: parent
                dense: radio.tightListings
                anchors.margins: parent.inset
                anchors.topMargin: parent.inset + (onAir.height ? onAir.height + (dense ? 4 : 6) : 0)
                selected: app.session.stationId
                onChosen: id => app.session.tune(id)
            }
        }
    }

    component PreviewDirectory: GlassCard {
        id: preview
        objectName: "radioDirectory"
        property bool favoritesOnly: true
        readonly property var matches: StationSearch.matches(app.session.catalog.stations,
            app.session.catalog.stationIds.filter(id => !favoritesOnly || app.session.favorites.includes(id)), "All", search.text)
        Row {
            x: 26
            y: 11
            spacing: 26
            LabelText {
                text: app.sampleMode ? "Station preview" : "Stations"
                px: 31
                bold: true
                height: 48
            }
            Rectangle {
                width: stage.ruleWidth
                height: 32
                color: "#50ffffff"
                anchors.verticalCenter: parent.verticalCenter
            }
            ActionKey {
                text: preview.favoritesOnly ? "Favorites" : "All stations"
                glyph: preview.favoritesOnly ? "heart" : "outline"
                ink: preview.favoritesOnly ? app.mint : "white"
                hint: "Toggle favorites filter"
                objectName: "filter"
                onClicked: preview.favoritesOnly = !preview.favoritesOnly
            }
        }
        ControlSurface {
            y: 14
            anchors.right: parent.right
            anchors.rightMargin: 28
            width: 355
            height: 46
            focused: search.activeFocus
            Glyph {
                x: 15
                width: 24
                height: 24
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
            }
            TextField {
                id: search
                objectName: "searchStations"
                x: 48
                height: parent.height
                width: parent.width - 96
                font.pixelSize: 21
                font.family: app.typeface
                color: "white"
                selectionColor: "#287583"
                placeholderTextColor: "#cfdfec"
                placeholderText: "Search stations"
                background: null
                onAccepted: if (preview.matches.length)
                    app.session.tune(preview.matches[0])
                Keys.onEscapePressed: {
                    clear();
                    stage.forceActiveFocus();
                }
            }
            IconKey {
                visible: search.text !== ""
                anchors.right: parent.right
                glyph: "close"
                iconSize: 20
                objectName: "clearStationSearch"
                hint: qsTr("Clear search")
                onClicked: {
                    search.clear();
                    search.forceActiveFocus();
                }
            }
        }
        Column {
            x: 15
            y: 76
            height: parent.height - 88
            width: parent.width - 30
            Repeater {
                model: preview.matches
                Item {
                    required property string modelData
                    property var info: app.session.catalog.stations[modelData]
                    property bool selected: app.session.stationId === modelData
                    width: parent.width
                    height: parent.height / (app.liveMode ? 2 : 4)
                    Rectangle {
                        width: parent.width
                        height: stage.ruleWidth
                        color: "#35ffffff"
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        color: selected ? app.accentFill(0x36, "#367ae6c7") : "transparent"
                        radius: 11
                    }
                    PressKey {
                        objectName: "station-" + modelData
                        width: parent.width - 82
                        height: parent.height
                        hint: (app.sampleMode ? "Select " : "Listen to ") + info.name
                        onClicked: app.session.tune(modelData)
                        Artwork {
                            stationId: modelData
                            x: 37
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(54, parent.height - 7)
                            height: width
                        }
                        LabelText {
                            x: parent.width * 0.108
                            height: parent.height
                            text: info.name
                            bold: true
                            px: 23
                        }
                        Glyph {
                            visible: !app.sampleMode && selected && app.session.playing && (!app.liveMode || app.session.player.stationId === modelData)
                            x: parent.width * 0.36
                            anchors.verticalCenter: parent.verticalCenter
                            name: "bars"
                            ink: app.mint
                            width: 30
                            height: 30
                        }
                        LabelText {
                            x: parent.width * 0.454
                            height: parent.height
                            text: info.call
                            px: 23
                        }
                        LabelText {
                            x: parent.width * 0.69
                            height: parent.height
                            text: info.city
                            px: 23
                        }
                    }
                    IconKey {
                        anchors.right: parent.right
                        anchors.rightMargin: 21
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: app.session.favorites.includes(modelData) ? "heart" : "outline"
                        iconSize: 32
                        ink: app.mint
                        objectName: "heart-" + modelData
                        hint: "Toggle favorite " + info.name
                        onClicked: app.session.toggleFavorite(modelData)
                    }
                }
            }
            LabelText {
                visible: !preview.matches.length
                text: "No matching stations"
                width: parent.width
                height: parent.height
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
