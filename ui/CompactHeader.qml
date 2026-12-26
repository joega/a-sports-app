import QtQuick

Item {
    objectName: "compactHeader"
    readonly property int currentTab: tabKeys.model.indexOf(compactHeader.slot?.tab ?? "Listen")
    function selectTab(index, reason) {
        const next = (index + tabKeys.count) % tabKeys.count;
        compactHeader.slot.tab = tabKeys.model[next];
        tabKeys.itemAt(next).forceActiveFocus(reason);
    }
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
                highlighted: compactHeader.slot?.tab === modelData
                text: modelData
                px: tabs.tight ? app.design.micro : 15
                onClicked: compactHeader.slot.tab = modelData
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
