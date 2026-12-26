import QtQuick

Item {
    id: desktop
    readonly property real noticeY: page.y + (page.item?.noticeY ?? 0)
    readonly property bool condensed: stage.narrow || stage.shortWindow
    readonly property Item activeSubview: page.item?.hasSubview ? page.item : null

    readonly property Item activePlayer: app.page === 3 ? page.item?.activePlayer ?? null : dock.item
    readonly property int currentTab: app.page
    function selectTab(index) {
        desktopHeader.item.selectTab(index);
    }
    Item {
        id: page
        objectName: "desktopPage"
        anchors.fill: parent
        anchors.leftMargin: stage.gutter
        anchors.rightMargin: stage.gutter
        anchors.topMargin: desktop.condensed ? 68 : 82
        anchors.bottomMargin: stage.gutter + (dock.visible ? dock.height + stage.panelGap : 0)
        readonly property var item: app.page === 0 ? home.item : destination.item

        // Retain just the two sports tabs once visited. Release both on
        // other routes, and never park an agenda with pending requests.
        property bool keepHome: false
        property bool keepScores: false
        // Busy slates can arrive after both pages are already open. Avoid
        // resolving feeds for a second, invisible board on each refresh.
        readonly property bool busySlate: app.liveMode && app.session.catalog.allGames.length > 48
        onBusySlateChanged: if (busySlate) {
            keepHome = false;
            keepScores = false;
        }
        Connections {
            target: app
            function onLeavingPage(nextPage) {
                if (page.busySlate || (nextPage !== 0 && nextPage !== 1)) {
                    page.keepHome = false;
                    page.keepScores = false;
                } else if (app.page === 0) {
                    page.keepHome = !desktop.activeSubview;
                } else if (app.page === 1) {
                    page.keepScores = true;
                }
            }
        }
        Loader {
            id: home
            anchors.fill: parent
            active: app.page === 0 || page.keepHome
            visible: app.page === 0
            enabled: visible
            source: "Following.qml"
        }
        Loader {
            id: destination
            anchors.fill: parent
            visible: app.page !== 0
            enabled: visible
            source: app.page === 0 && !page.keepScores ? ""
                : app.page === 3 ? "Radio.qml" : !app.liveMode ? "Browse.qml"
                : app.page === 4 ? "Library.qml" : "LiveBrowse.qml"
        }
    }
    Loader {
        id: dock
        active: app.page !== 3 && (app.session.player.hasSession || app.dvr.activeCount > 0)
        visible: active
        sourceComponent: Player {
            objectName: "playerStrip"
            mode: "strip"
        }
        // Only animate the incoming strip. Relayout the scoreboard once,
        // and drop the strip immediately when playback or recording ends.
        onVisibleChanged: {
            appearance.stop();
            if (visible && canFade)
                appearance.start();
        }
        NumberAnimation {
            id: appearance
            target: dock
            property: "opacity"
            from: 0.48
            to: 1
            duration: 150
            easing.type: Easing.OutQuad
            onStopped: dock.opacity = 1
        }
        readonly property bool canFade: app.motion && !app.demoCapture && !app.highContrast
        onCanFadeChanged: if (!canFade) appearance.stop()
        x: stage.gutter
        width: parent.width - 2 * x
        height: stage.shortWindow ? 108 : Math.min(140, Math.max(120, parent.height * 0.115))
        anchors.bottom: parent.bottom
        anchors.bottomMargin: stage.gutter
    }
}
