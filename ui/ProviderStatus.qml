import QtQuick
import QtQuick.Controls.Basic

// Both snapshots belong to the shared scoreboard. Switching dates here
// never changes what it polls or requests a retry.
SportsDialog {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var feed: catalog.source
    readonly property bool separateDates: feed.selected.some(id =>
        feed.statusByLeague[id]?.date !== feed.liveStatusByLeague[id]?.date)
    property bool live: false
    readonly property var snapshot: live && separateDates ? feed.liveStatusByLeague : feed.statusByLeague
    readonly property string viewed: Qt.formatDate(catalog.dateFor(catalog.day), "MMM d, yyyy")

    function sourceName(provider) {
        switch (provider) {
        case "nhl": return qsTr("NHL")
        case "espn": return qsTr("ESPN")
        case "mlb-stats": return qsTr("MLB StatsAPI (fallback)")
        case "fixture": return qsTr("Local fixture")
        default: return qsTr("Unavailable")
        }
    }
    function sourceLabel(status) {
        if (!status.lastProvider)
            return qsTr("Next source  %1").arg(sourceName(status.nextProvider));
        const source = sourceName(status.lastProvider);
        return status.lastProvider !== status.nextProvider && status.lastProvider !== "fixture"
            ? qsTr("Last  %1    ·    Next  %2").arg(source).arg(sourceName(status.nextProvider))
            : source;
    }
    function stateLabel(status) {
        if (status.sharedPause)
            return qsTr("Shared pause");
        if (status.state === "paused")
            return qsTr("Paused");
        if (status.errorCode === "partial-data")
            return qsTr("Partial");
        if (status.state === "stale")
            return qsTr("Stale");
        if (status.state === "fresh")
            return qsTr("Current");
        return status.state === "loading" ? qsTr("Waiting") : qsTr("Unavailable");
    }
    function failureLabel(status) {
        if (!status.failures)
            return qsTr("No failures");
        let reason;
        switch (status.errorCode) {
        case "partial-data": reason = qsTr("Incomplete data"); break;
        case "invalid-data": reason = qsTr("Invalid data"); break;
        case "timeout": reason = qsTr("Timed out"); break;
        case "offline": reason = qsTr("Cannot reach provider"); break;
        case "tls": reason = qsTr("Secure connection failed"); break;
        case "rate-limited": reason = qsTr("Provider requested a pause"); break;
        case "server": reason = qsTr("Server error"); break;
        case "rejected": reason = qsTr("Response rejected"); break;
        default: reason = qsTr("Unavailable");
        }
        return qsTr("%1  ·  Failures %2").arg(reason).arg(status.failures);
    }
    function timestamp(ms) {
        return Qt.formatDateTime(new Date(ms), "MMM d, h:mm:ss AP");
    }
    function nextCheck(status) {
        if (status.refreshing)
            return qsTr("Checking now…");
        if (!feed.enabled)
            return qsTr("Polling off");
        return status.retryAt > feed.nowMs ? qsTr("Next check  %1").arg(timestamp(status.retryAt))
            : qsTr("Next check queued");
    }

    title: qsTr("Score providers")
    panelWidth: 1120
    panelHeight: 233 + Math.max(1, Math.min(5, feed.selected.length)) * 126
    Row {
        visible: page.separateDates
        spacing: 8
        ActionKey {
            objectName: "providerViewed"
            text: page.viewed
            width: 205
            ink: page.live ? "white" : "#10263c"
            fill: page.live ? "#14ffffff" : app.mint
            onClicked: page.live = false
        }
        ActionKey {
            objectName: "providerLive"
            text: qsTr("Live today")
            width: 168
            ink: page.live ? "#10263c" : "white"
            fill: page.live ? app.mint : "#14ffffff"
            onClicked: page.live = true
        }
    }
    LabelText {
        height: 48
        text: page.viewed
        bold: true
        visible: !page.separateDates
    }
    LabelText {
        height: 48
        anchors.right: parent.right
        text: qsTr("Local time   ·   Shared pauses affect the same host")
        color: "#c1d6e9"
        px: 19
    }
    LabelText {
        visible: !list.count
        anchors.centerIn: list
        text: qsTr("Enable a league to see its provider status.")
    }
    ListView {
        id: list
        objectName: "providerList"
        y: 70
        width: parent.width
        height: parent.height - y - 45
        clip: true
        model: page.feed.selected
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: count > 0
        keyNavigationEnabled: true
        ScrollBar.vertical: ScrollBar {}
        Component.onCompleted: Qt.callLater(function() {
            if (list.count)
                list.forceActiveFocus(Qt.TabFocusReason);
        })
        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Home: currentIndex = 0; break;
            case Qt.Key_End: currentIndex = count - 1; break;
            case Qt.Key_PageUp: currentIndex = Math.max(0, currentIndex - 5); break;
            case Qt.Key_PageDown: currentIndex = Math.min(count - 1, currentIndex + 5); break;
            default: return;
            }
            event.accepted = true;
        }
        delegate: Item {
            id: row
            required property string modelData
            readonly property var health: page.snapshot?.[modelData] ?? ({})
            readonly property bool current: ListView.isCurrentItem && list.activeFocus
            readonly property bool healthy: health.state === "fresh" && !health.errorCode
            width: list.width - 15
            height: 126
            Accessible.role: Accessible.StaticText
            Accessible.name: [league.text, statusText.text, source.text, success.text, next.text, failure.text].join(", ")
            ControlSurface {
                width: parent.width
                height: parent.height - 9
                radius: 15
                color: row.current ? app.accentFill(0x1c) : "#11ffffff"
                outlined: row.current
                border.color: app.mint
                LabelText {
                    id: league
                    x: 20
                    y: 15
                    bold: true
                    text: page.catalog.leagueName(row.modelData) + (row.health.date && row.health.date !== page.catalog.day && row.health.date !== page.feed.today.replace(/-/g, "")
                        ? "  " + Qt.formatDate(page.catalog.dateFor(row.health.date), "M/d") : "")
                    px: 25
                }
                LabelText {
                    id: statusText
                    objectName: "providerState-" + row.modelData
                    x: 20
                    y: 63
                    text: page.stateLabel(row.health)
                    color: row.healthy ? app.mint : "#ffcf9a"
                    bold: true
                    px: 20
                }
                LabelText {
                    id: source
                    objectName: "providerSource-" + row.modelData
                    x: 210
                    y: 16
                    width: 510
                    text: page.sourceLabel(row.health)
                    bold: true
                    px: 21
                }
                LabelText {
                    id: failure
                    objectName: "providerFailures-" + row.modelData
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    y: 17
                    text: page.failureLabel(row.health)
                    px: 19
                    color: row.health.failures ? "#ffcf9a" : "#bed4ea"
                }
                LabelText {
                    id: success
                    objectName: "providerSuccess-" + row.modelData
                    x: 210
                    y: 63
                    px: 19
                    color: "#d0e1f2"
                    text: row.health.updatedAt ? qsTr("Last success  %1").arg(page.timestamp(row.health.updatedAt))
                        : qsTr("No successful check yet")
                }
                LabelText {
                    id: next
                    objectName: "providerNext-" + row.modelData
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    y: 63
                    px: 19
                    color: row.health.refreshing ? app.mint : "#d0e1f2"
                    text: page.nextCheck(row.health)
                }
            }
        }
    }
    LabelText {
        anchors.bottom: parent.bottom
        px: 18
        color: "#bed4ea"
        text: qsTr("The last successful source stays visible when a retry switches providers.")
    }
}
