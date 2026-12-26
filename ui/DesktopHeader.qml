import QtQuick

Item {
    id: desktop
    readonly property bool condensed: stage.narrow || stage.shortWindow
    readonly property int currentTab: app.page
    readonly property list<Item> pageTabs: [following, scores, standings, radio, library]
    function selectTab(index) {
        const next = (index + pageTabs.length) % pageTabs.length;
        if (next !== currentTab)
            app.navigate(next);
        pageTabs[next].forceActiveFocus(Qt.TabFocusReason);
    }

    component PageTab: NavigationTab {
        objectName: "tab" + pageIndex
        readonly property bool current: app.page === pageIndex
        width: implicitWidth + navigation.tabPadding
        height: header.height
        px: navigation.tabSize
        highlighted: current
        onClicked: app.navigate(pageIndex)
    }

    component ToolKey: ActionKey {
        width: stage.narrow ? 48 : 54
        height: header.height - 6
        iconSize: stage.narrow ? 24 : 25
    }

    Item {
        id: header
        visible: !app.liveMode || app.overlay !== "Background"
        x: stage.gutter
        y: desktop.condensed ? 8 : 15
        width: parent.width - 2 * x
        height: desktop.condensed ? 52 : 56

        Item {
            id: navigation
            anchors.left: parent.left
            anchors.right: toolbar.left
            height: parent.height
            Accessible.role: Accessible.PageTabList
            Accessible.name: "Main navigation"
            // Reserve the button insets and row gaps before fitting a wider
            // fallback typeface. Both groups keep the same type size.
            TextMetrics {
                id: normalTabs
                font.family: app.typeface
                font.pixelSize: stage.narrow ? 22 : app.design.section
                text: following.text + scores.text + standings.text
            }
            readonly property int tabSize: Math.max(16, Math.floor(normalTabs.font.pixelSize
                * Math.min(1, (width / 2 - 3 * 22 - 2 * sports.spacing - 12) / Math.max(1, normalTabs.advanceWidth))))
            // Keep a little space on both sides of the longer group when tiled.
            readonly property real sportsWidth: following.implicitWidth + scores.implicitWidth
                                                + standings.implicitWidth + 2 * sports.spacing
            readonly property real tabPadding: Math.max(10, Math.min(stage.narrow ? 14 : 26,
                                                                    (width / 2 - sportsWidth - 24) / 3))
            Row {
                id: sports
                x: parent.width * 0.25 - width / 2
                spacing: stage.narrow ? 4 : app.design.gap
                PageTab { id: following; pageIndex: 0; text: "Following" }
                PageTab { id: scores; pageIndex: 1; text: "Scores" }
                PageTab { id: standings; pageIndex: 2; text: "Standings" }
            }
            Row {
                x: parent.width * 0.75 - width / 2
                spacing: sports.spacing
                PageTab { id: radio; pageIndex: 3; text: "Radio" }
                PageTab { id: library; pageIndex: 4; text: "Library"; dot: app.dvr.activeCount > 0 }
            }
        }

        ControlSurface {
            id: toolbar
            objectName: "navigationTools"
            anchors.right: parent.right
            width: tools.width + 8
            height: header.height
            radius: app.design.controlRadius + 4
            color: app.design.surface
            Row {
                id: tools
                anchors.centerIn: parent
                spacing: stage.narrow ? 2 : 6
                ToolKey {
                    glyph: app.liveMode ? "heart" : "panel"
                    hint: app.liveMode ? "Manage teams and leagues" : "Choose a scene"
                    objectName: "scenes"
                    onClicked: app.overlay = app.liveMode ? "Following" : "Scenes"
                }
                ToolKey {
                    glyph: "refresh"
                    hint: app.liveMode ? "Refresh scores" : "Switch sample matchup"
                    objectName: "refresh"
                    onClicked: app.liveMode ? app.session.catalog.source.refresh() : app.chooseGame(app.session.alternateGameId)
                }
                ToolKey {
                    glyph: "settings"
                    objectName: "settings"
                    hint: app.updateNotice ? qsTr("Settings · App update available") : qsTr("Settings")
                    Rectangle {
                        objectName: "updateNotice"
                        visible: app.updateNotice
                        width: 11
                        height: width
                        radius: width / 2
                        color: app.mint
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        y: 4
                    }
                    onClicked: app.overlay = "Settings"
                }
                ToolKey {
                    glyph: "compact"
                    hint: "Compact mode  ·  Ctrl+E"
                    objectName: "compactButton"
                    onClicked: app.togglePlayerSize()
                }
            }
        }
    }
}
