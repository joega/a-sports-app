import QtQuick
import QtQuick.Controls.Basic

// A single column also serves the list. Keeping one view preserves the current
// game and the delegates' change baselines when the layout switches.
GridView {
    id: view
    property bool gridMode: false
    property string density: "standard"
    property real availableHeight: height
    property real rowHeight: 0
    readonly property int columns: gridMode ? Math.max(1, Math.min(count, Math.floor(width / 390))) : 1
    readonly property int rowCount: Math.ceil(count / columns)
    readonly property int pageStep: columns * Math.max(1, Math.floor(height / cellHeight))
    cellWidth: Math.max(1, Math.floor(width / columns))
    cellHeight: {
        if (rowHeight > 0)
            return rowHeight;
        if (density === "compact")
            return gridMode ? 196 : 64;
        if (density === "comfortable")
            return gridMode ? 244 : 96;
        // Fit whole rows when possible, without stretching a short slate or
        // squeezing the status and action lines on a busy day.
        const minimum = gridMode ? 204 : 70;
        // A lone result gets the full card. On longer slates leave
        // Comfortable room to enlarge the standard rows.
        const maximum = rowCount === 1 ? (gridMode ? 244 : 96) : (gridMode ? 232 : 88);
        const fit = Math.max(1, Math.floor(availableHeight / minimum));
        const rows = Math.max(1, Math.min(rowCount, fit));
        return Math.max(minimum, Math.min(maximum, Math.floor(availableHeight / rows)));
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
    onHeightChanged: if (activeFocus) Qt.callLater(keepSelectionVisible)
    onCellHeightChanged: if (activeFocus) Qt.callLater(keepSelectionVisible)
    onColumnsChanged: if (activeFocus) Qt.callLater(keepSelectionVisible)

    function focusRow(index) {
        if (!count)
            return;
        currentIndex = Math.min(Math.max(index, 0), count - 1);
        keepSelectionVisible();
        currentItem?.focusKey();
    }
}
