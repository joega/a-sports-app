import QtQuick

SportsDialog {
    id: calendar
    title: "Scores calendar"
    panelWidth: 700
    panelHeight: 735
    readonly property var catalog: app.session.catalog
    property date month: catalog.dateFor(catalog.day)
    function shift(offset) {
        month = new Date(month.getFullYear(), month.getMonth() + offset, 1, 12);
    }
    function choose(key) {
        catalog.selectDate(key);
        app.navigate(1);
    }
    Row {
        spacing: 10
        ActionKey {
            objectName: "previousMonth"
            glyph: "left"
            hint: "Previous month"
            onClicked: calendar.shift(-1)
        }
        LabelText {
            width: 370
            height: 48
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDate(calendar.month, "MMMM yyyy")
            bold: true
        }
        ActionKey {
            objectName: "nextMonth"
            glyph: "right"
            hint: "Next month"
            onClicked: calendar.shift(1)
        }
        ActionKey {
            objectName: "calendarToday"
            text: "Today"
            ink: app.mint
            onClicked: calendar.choose("")
        }
    }
    Grid {
        y: 77
        columns: 7
        spacing: 7
        Repeater {
            model: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            LabelText {
                required property string modelData
                width: 84
                height: 47
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: "#c2d5e8"
                px: 21
            }
        }
        Repeater {
            model: 42
            ActionKey {
                required property int index
                readonly property date day: {
                    const first = new Date(calendar.month.getFullYear(), calendar.month.getMonth(), 1, 12);
                    first.setDate(1 + index - first.getDay());
                    return first;
                }
                readonly property string key: Qt.formatDate(day, "yyyyMMdd")
                objectName: "calendar-" + key
                width: 84
                height: 70
                framed: key === Qt.formatDate(new Date(), "yyyyMMdd")
                fill: key === calendar.catalog.day ? app.mint : "#14ffffff"
                ink: key === calendar.catalog.day ? "#10263c" : day.getMonth() === calendar.month.getMonth() ? "white" : "#98acc3"
                text: String(day.getDate())
                hint: Qt.formatDate(day, "dddd, MMMM d, yyyy")
                onClicked: calendar.choose(key)
            }
        }
    }
}
