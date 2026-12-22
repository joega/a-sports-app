import QtQuick
import "../scores/model/DateModel.js" as Dates

SportsDialog {
    id: calendar
    title: qsTr("Scores calendar")
    panelWidth: 1250
    panelHeight: 804
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.schedule
    readonly property var leagues: catalog.enabledLeagues.filter(id => !app.session.radio.standingsHidden(id))
    property string selected: Dates.localDateKey(catalog.dateFor(catalog.day))
    property date month: Dates.parseDateKey(selected)
    readonly property var table: leagues.length ? service.day(selected, leagues) : null
    readonly property string compactDate: Dates.providerDateKey(selected)
    readonly property var context: ({overlay: "Calendar", team: "", date: compactDate})

    function shift(offset) {
        month = new Date(month.getFullYear(), month.getMonth() + offset, 1, 12);
    }
    function choose(key) {
        list.restore = null;
        selected = key;
        month = Dates.parseDateKey(key);
        list.positionViewAtBeginning();
        Qt.callLater(load);
    }
    function load() {
        if (leagues.length)
            service.loadDay(selected, false, leagues);
        else
            service.cancel();
    }
    function move(key, delta) {
        const destination = Dates.addDays(key, delta);
        const date = Dates.parseDateKey(destination);
        month = date;
        const first = new Date(date.getFullYear(), date.getMonth(), 1);
        cells.itemAt(first.getDay() + date.getDate() - 1)?.forceActiveFocus(Qt.TabFocusReason);
    }
    Component.onCompleted: {
        const back = app.agendaReturn;
        if (back?.overlay === "Calendar") {
            selected = Dates.localDateKey(catalog.dateFor(back.date));
            if (back.gameId)
                list.restore = back;
            app.agendaReturn = null;
        }
        Qt.callLater(load);
    }
    Component.onDestruction: service?.cancel()
    onLeaguesChanged: Qt.callLater(load)
    Connections {
        target: calendar.service
        function onTodayChanged() { Qt.callLater(calendar.load); }
    }

    Row {
        spacing: 8
        ActionKey {
            objectName: "previousMonth"
            glyph: "left"
            hint: qsTr("Previous month")
            onClicked: calendar.shift(-1)
        }
        LabelText {
            width: 293
            height: 48
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDate(calendar.month, "MMMM yyyy")
            bold: true
        }
        ActionKey {
            objectName: "nextMonth"
            glyph: "right"
            hint: qsTr("Next month")
            onClicked: calendar.shift(1)
        }
        ActionKey {
            objectName: "calendarToday"
            text: qsTr("Today")
            ink: app.mint
            onClicked: calendar.choose(calendar.service.today)
        }
    }
    Grid {
        y: 65
        columns: 7
        spacing: 6
        Repeater {
            model: 7
            LabelText {
                required property int index
                width: 65
                height: 46
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDate(new Date(2023, 0, index + 1), "ddd")
                color: "#c2d5e8"
                px: 19
            }
        }
        Repeater {
            id: cells
            model: 42
            ActionKey {
                required property int index
                readonly property date day: {
                    const first = new Date(calendar.month.getFullYear(), calendar.month.getMonth(), 1, 12);
                    first.setDate(1 + index - first.getDay());
                    return first;
                }
                readonly property string key: Dates.localDateKey(day)
                readonly property bool chosen: key === calendar.selected
                objectName: "calendar-" + Dates.providerDateKey(key)
                width: 65
                height: 65
                framed: key === calendar.service.today
                fill: chosen ? app.mint : "#14ffffff"
                ink: chosen ? "#10263c" : day.getMonth() === calendar.month.getMonth() ? "white" : "#98acc3"
                text: String(day.getDate())
                hint: Qt.formatDate(day, "dddd, MMMM d, yyyy")
                onClicked: calendar.choose(key)
                Keys.onLeftPressed: calendar.move(key, -1)
                Keys.onRightPressed: calendar.move(key, 1)
                Keys.onUpPressed: calendar.move(key, -7)
                Keys.onDownPressed: calendar.move(key, 7)
                Keys.onReturnPressed: calendar.choose(key)
                Keys.onEnterPressed: calendar.choose(key)
            }
        }
    }
    ActionKey {
        objectName: "calendarFavorites"
        width: 491
        height: 62
        y: 583
        glyph: "heart"
        text: qsTr("Favorites schedule")
        framed: true
        ink: app.mint
        onClicked: {
            app.previewId = "";
            app.overlay = "Schedule";
        }
    }
    Rectangle {
        x: 518
        width: 1
        height: parent.height
        color: "#36ffffff"
    }
    Item {
        x: 547
        width: parent.width - x
        height: parent.height
        LabelText {
            width: parent.width - 244
            height: 48
            text: Qt.formatDate(Dates.parseDateKey(calendar.selected), "dddd, MMM d")
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 18
            bold: true
            px: 26
        }
        Row {
            anchors.right: parent.right
            spacing: 10
            ActionKey {
                objectName: "calendarRefresh"
                glyph: "refresh"
                hint: qsTr("Refresh agenda")
                enabled: !!calendar.table?.canRefresh
                opacity: enabled ? 1 : 0.45
                onClicked: calendar.service.loadDay(calendar.selected, true, calendar.leagues)
            }
            ActionKey {
                objectName: "calendarScores"
                text: qsTr("Open scores")
                glyph: "right"
                fill: app.accentFill(0x28)
                ink: app.mint
                width: 182
                px: 21
                onClicked: app.openAgendaDate(calendar.compactDate, calendar.context)
            }
        }
        LabelText {
            objectName: "calendarStatus"
            y: 53
            width: parent.width
            height: 83
            px: 18
            wrapMode: Text.Wrap
            color: calendar.table?.partial || calendar.table?.stale ? "#ffcf9a" : "#c4d8ed"
            text: !calendar.catalog.enabledLeagues.length ? qsTr("Enable a league to browse games.")
                : !calendar.leagues.length ? qsTr("Agenda hidden to protect scores.")
                : [calendar.leagues.length < calendar.catalog.enabledLeagues.length ? qsTr("Protected leagues hidden") : "",
                    calendar.table?.message, calendar.table?.lastSuccessAt ? qsTr("Updated %1").arg(
                        Qt.formatDateTime(new Date(calendar.table.lastSuccessAt), "MMM d h:mm AP")) : ""].filter(Boolean).join("\n")
        }
        AgendaList {
            id: list
            objectName: "agendaList"
            table: calendar.table
            y: 145
            width: parent.width
            height: parent.height - y
            games: calendar.table?.games ?? []
            singleDay: true
            context: calendar.context
        }
        LabelText {
            visible: !!calendar.table?.hasData && !calendar.table?.loading && !list.count
            anchors.centerIn: list
            text: qsTr("No games listed for this day")
            color: "#c4d8ed"
        }
    }
}
