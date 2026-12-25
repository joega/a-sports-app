import QtQuick
import QtQuick.Controls.Basic

// A single column also serves the list. Keeping one view preserves the current
// game and the delegates' change baselines when the layout switches.
GridView {
    id: view
    property bool gridMode: false
    property string density: "standard"
    property real rowHeight: 82
    readonly property int columns: gridMode ? Math.max(1, Math.floor(width / 390)) : 1
    readonly property int pageStep: columns * Math.max(1, Math.floor(height / cellHeight))
    cellWidth: Math.max(1, Math.floor(width / columns))
    cellHeight: {
        if (!gridMode)
            return rowHeight;
        if (density === "compact" || density === "comfortable")
            return density === "compact" ? 196 : 244;
        // At the minimum window, make room for the full second action bar.
        const half = Math.floor(height / 2);
        return half >= 204 && half < 220 ? half : 220;
    }
    clip: true
    keyNavigationEnabled: false
    reuseItems: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {
        policy: view.contentHeight > view.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    }

    function keepSelectionVisible() {
        // Qt 6.8 defers cell geometry until polish after a List/Grid change.
        forceLayout();
        if (currentIndex >= 0)
            positionViewAtIndex(currentIndex, GridView.Contain);
    }
    onGridModeChanged: Qt.callLater(keepSelectionVisible)
    onColumnsChanged: if (activeFocus) Qt.callLater(keepSelectionVisible)

    function focusRow(index) {
        if (!count)
            return;
        currentIndex = Math.min(Math.max(index, 0), count - 1);
        keepSelectionVisible();
        currentItem?.focusKey();
    }
}
