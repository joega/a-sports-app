import QtQuick

SportsDialog {
    id: settings
    title: "Alerts, ticker & desktop"
    panelWidth: 820
    // Wrapped text and font metrics can push the last team toggle past
    // the viewport. Include the whole column in the dialog's scroll range.
    panelHeight: Math.max(page === 3 ? 442 : page === 4 ? 760 : 682, settingsColumn.implicitHeight + 126)
    property int page: app.fromSettings ? app.dailyStartPage : 0
    readonly property var catalog: app.session.catalog
    readonly property var favorites: catalog.favoriteTeams
    property int index: 0
    readonly property string team: favorites[index] ?? ""
    readonly property var custom: app.daily.prefs.teamAlerts?.[team] ?? null
    readonly property var events: [
        ["startAlerts", "Game starts"], ["scoreAlerts", "Score changes"],
        ["closeAlerts", "Close games"], ["finalAlerts", "Final scores"],
        ["reminders", "Pregame reminders"]
    ]

    function time(minutes) {
        return Qt.formatTime(new Date(2000, 0, 1, 0, minutes), "h:mm AP");
    }

    function changeTeam(options) {
        const teams = Object.assign({}, app.daily.prefs.teamAlerts ?? {});
        if (options)
            teams[team] = options;
        else
            delete teams[team];
        app.daily.setOption("teamAlerts", teams);
    }

    component Note: LabelText {
        width: parent.width
        px: 20
        wrapMode: Text.Wrap
        color: "#c4d5e2"
    }

    component Choice: ActionKey {
        required property bool selected
        framed: true
        px: 21
        ink: selected ? app.mint : "white"
        fill: selected ? app.accentFill(0x32, "#323fcfbd") : "transparent"
    }

    component Toggle: ActionKey {
        required property string option
        required property string caption
        property bool forTeam: false
        readonly property bool selected: forTeam ? settings.custom?.[option] ?? app.daily[option] : app.daily[option]
        objectName: "toggle-" + option
        width: parent.width
        height: 47
        opacity: enabled ? 1 : 0.6
        hint: caption + (selected ? " · On" : " · Off")
        onClicked: {
            if (forTeam)
                settings.changeTeam(Object.assign({}, settings.custom, {[option]: !selected}));
            else if (option === "reminders")
                app.session.save({reminders: !selected, reminderMinutes: app.daily.reminderMinutes});
            else
                app.daily.setOption(option, !selected);
        }
        LabelText { px: 22; x: 2; height: parent.height; text: parent.caption }
        LabelText {
            anchors.right: parent.right
            height: parent.height
            text: parent.selected ? "On" : "Off"
            color: parent.selected ? app.mint : "#c4d5e2"
            px: 21
            bold: true
        }
    }

    component TimeControl: Row {
        required property string option
        required property string caption
        readonly property int minute: app.daily[option]
        spacing: 8
        LabelText { width: 70; text: parent.caption; height: 48; px: 21 }
        ActionKey {
            objectName: parent.option + "Earlier"
            text: "−"
            hint: parent.caption + " 30 minutes earlier"
            framed: true
            onClicked: app.daily.setOption(parent.option, (parent.minute + 1410) % 1440)
        }
        LabelText {
            width: 130
            height: 48
            text: settings.time(parent.minute)
            horizontalAlignment: Text.AlignHCenter
            color: app.mint
        }
        ActionKey {
            objectName: parent.option + "Later"
            text: "+"
            hint: parent.caption + " 30 minutes later"
            framed: true
            onClicked: app.daily.setOption(parent.option, (parent.minute + 30) % 1440)
        }
    }

    Column {
        id: settingsColumn
        width: parent.width
        spacing: 12
        Row {
            spacing: 12
            Repeater {
                model: ["Alerts", "Teams", "Ticker", "Desktop", "Sportray"]
                ActionKey {
                    required property int index
                    required property string modelData
                    objectName: "daily" + modelData
                    width: 141
                    px: 21
                    text: index === 1 ? "Team alerts" : modelData
                    ink: settings.page === index ? app.mint : "#c4d5e2"
                    onClicked: settings.page = index
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: settings.page === parent.index ? 3 : 1
                        color: settings.page === parent.index ? app.mint : "#50ffffff"
                    }
                }
            }
        }
        Row {
            visible: settings.page !== 2 && settings.page !== 3
            spacing: 18
            Choice {
                objectName: "toggle-alerts"
                selected: app.daily.alerts
                text: selected ? "Alerts on" : "Alerts off"
                width: 164
                onClicked: app.daily.setOption("alerts", !selected)
            }
            Note {
                width: 570
                height: 48
                text: (app.daily.desktopAlerts ? "Desktop" : "In app") + "   ·   "
                    + (app.daily.quietHours ? "Quiet from " + settings.time(app.daily.quietStart) + " to " + settings.time(app.daily.quietEnd)
                                            : "Quiet hours off")
            }
        }
        Column {
            visible: settings.page === 0
            width: parent.width
            spacing: 8
            Note {
                height: 54
                color: app.gameAlerts.saveFailed ? "#ffbb88" : "#c4d5e2"
                text: app.gameAlerts.saveFailed ? "Couldn’t save alert history. Delivery is paused until the next successful save."
                    : "Only favorites and watched games send alerts, even while you browse another date. Protected games stay silent."
            }
            Grid {
                columns: 2
                columnSpacing: 36
                Repeater {
                    model: settings.events.slice(0, 4)
                    Toggle {
                        required property var modelData
                        option: modelData[0]
                        caption: modelData[1]
                        width: 360
                    }
                }
            }
            Row {
                spacing: 16
                Toggle { width: 300; option: "reminders"; caption: "Pregame reminders" }
                Repeater {
                    model: [5, 15, 30, 60]
                    Choice {
                        required property int modelData
                        objectName: "reminder" + modelData
                        text: modelData + " min"
                        width: 98
                        selected: app.daily.reminderMinutes === modelData
                        onClicked: app.session.save({reminders: app.daily.reminders, reminderMinutes: modelData})
                    }
                }
            }
            Toggle { option: "quietHours"; caption: "Quiet hours  ·  Local time" }
            Row {
                spacing: 62
                TimeControl { option: "quietStart"; caption: "From" }
                TimeControl { option: "quietEnd"; caption: "Until" }
            }
            Row {
                spacing: 12
                Choice {
                    objectName: "inAppDelivery"
                    text: "In app"
                    width: 156
                    selected: !app.daily.desktopAlerts
                    onClicked: app.daily.setOption("desktopAlerts", false)
                }
                Choice {
                    objectName: "desktopDelivery"
                    text: "Desktop"
                    width: 156
                    selected: app.daily.desktopAlerts
                    onClicked: app.daily.setOption("desktopAlerts", true)
                }
                ActionKey {
                    objectName: "testDelivery"
                    text: "Send test"
                    width: 176
                    framed: true
                    onClicked: app.daily.testDelivery()
                }
                ActionKey {
                    objectName: "snoozeAlerts"
                    text: app.daily.snoozed ? "Resume alerts" : "Snooze 1 hour"
                    width: 232
                    framed: true
                    onClicked: app.daily.setOption("snoozedUntilMs", app.daily.snoozed ? 0 : Date.now() + 3600000)
                }
            }
            Note {
                text: app.daily.snoozed ? "Snoozed until " + Qt.formatTime(new Date(app.daily.prefs.snoozedUntilMs), "h:mm AP")
                    : app.daily.quietHours && app.daily.quietStart === app.daily.quietEnd ? "Matching times silence alerts all day."
                    : app.daily.quietNow ? "Quiet hours are active. Test notifications still work."
                    : app.daily.desktopAlerts ? "If desktop delivery is unavailable, alerts appear here in the app."
                    : "In-app alerts appear inside the window. Select one to open the game."
            }
        }
        Column {
            width: parent.width
            visible: settings.page === 1
            spacing: 12
            Note {
                text: !settings.team ? "Add a favorite in Following to set team alerts."
                    : "A favorite can have its own alerts. Either team can trigger a single alert. Watched games also use your defaults."
            }
            Row {
                visible: !!settings.team
                spacing: 12
                ActionKey {
                    objectName: "previousFavorite"
                    text: "‹"
                    hint: "Previous favorite"
                    framed: true
                    width: 56
                    onClicked: settings.index = (settings.index + settings.favorites.length - 1) % settings.favorites.length
                }
                LabelText {
                    width: 620
                    height: 48
                    horizontalAlignment: Text.AlignHCenter
                    bold: true
                    text: (settings.catalog.teams[settings.team]?.name ?? settings.team)
                        + "  ·  " + (settings.index + 1) + " of " + settings.favorites.length
                }
                ActionKey {
                    objectName: "nextFavorite"
                    text: "›"
                    hint: "Next favorite"
                    framed: true
                    width: 56
                    onClicked: settings.index = (settings.index + 1) % settings.favorites.length
                }
            }
            Choice {
                visible: !!settings.team
                objectName: "customTeam"
                width: parent.width
                text: selected ? "Use default alerts again" : "Customize alerts for this team"
                selected: !!settings.custom
                onClicked: {
                    const defaults = {};
                    for (const [key] of settings.events)
                        defaults[key] = app.daily[key];
                    settings.changeTeam(selected ? null : defaults);
                }
            }
            Repeater {
                model: settings.team ? settings.events : []
                Toggle {
                    required property var modelData
                    option: modelData[0]
                    caption: modelData[1]
                    objectName: "team-" + option
                    forTeam: true
                    enabled: !!settings.custom
                }
            }
            Row {
                visible: !!settings.custom
                spacing: 10
                LabelText { width: 132; height: 48; px: 20; text: qsTr("Remind me") }
                Repeater {
                    model: [0, 5, 15, 30, 60]
                    Choice {
                        required property int modelData
                        objectName: "teamReminder" + modelData
                        text: modelData ? qsTr("%1 min").arg(modelData) : qsTr("Default (%1 min)").arg(app.daily.reminderMinutes)
                        width: modelData ? 92 : 202
                        px: 19
                        selected: (settings.custom?.reminderMinutes ?? 0) === modelData
                        onClicked: {
                            const options = Object.assign({}, settings.custom);
                            if (modelData)
                                options.reminderMinutes = modelData;
                            else
                                delete options.reminderMinutes;
                            settings.changeTeam(options);
                        }
                    }
                }
            }
            Note {
                visible: !!settings.team
                text: qsTr("The earliest enabled reminder wins. Quiet hours and snooze apply to every team.")
            }
        }
        Column {
            visible: settings.page === 2
            width: parent.width
            spacing: 18
            Toggle { option: "ticker"; caption: "Show ticker" }
            Note { text: "The ticker shows today’s games in Following. Select a matchup to open it, even while browsing another day." }
            LabelText { text: "Screen edge"; bold: true }
            Row {
                spacing: 12
                Repeater {
                    model: ["Top", "Bottom"]
                    Choice {
                        required property string modelData
                        objectName: "ticker" + modelData
                        text: modelData
                        width: 372
                        selected: (app.daily.prefs.tickerPosition ?? "bottom") === modelData.toLowerCase()
                        onClicked: app.daily.setOption("tickerPosition", modelData.toLowerCase())
                    }
                }
            }
            LabelText { text: "Scroll speed"; bold: true }
            Row {
                spacing: 12
                Repeater {
                    model: ["Slow", "Normal", "Fast"]
                    Choice {
                        required property string modelData
                        objectName: "ticker" + modelData
                        text: modelData
                        width: 244
                        selected: (app.daily.prefs.tickerSpeed ?? "normal") === modelData.toLowerCase()
                        onClicked: app.daily.setOption("tickerSpeed", modelData.toLowerCase())
                    }
                }
            }
            Toggle { option: "tickerPaused"; caption: "Pause scrolling" }
            Note { text: app.motion ? "Extra games scroll automatically. Hover or press P to pause. Use the arrow keys to step through games."
                                    : "Motion is off. Use the arrow keys to step through games." }
            Note {
                visible: Qt.platform.pluginName.startsWith("wayland") && !app.tickerAnchored
                text: "If your desktop manages placement, drag the ticker by its grip."
            }
        }
        Column {
            visible: settings.page === 3
            width: parent.width
            spacing: 20
            LabelText { text: "When closing the main window"; bold: true }
            Choice {
                objectName: "toggle-background"
                selected: app.daily.available && (app.daily.background || app.daily.keepIfBusy)
                text: !app.daily.available ? "Exit on close" : app.daily.keepIfBusy ? "Keep if busy"
                    : app.daily.background ? "Always use tray" : "Exit on close"
                hint: text + " · Change what happens on close"
                enabled: app.daily.available
                opacity: enabled ? 1 : 0.55
                onClicked: app.daily.cycleCloseMode()
            }
            Note {
                text: !app.daily.available ? "No tray detected. Closing the window quits the app."
                    : app.daily.keepIfBusy ? "Stay in the tray for playback, local recordings or enabled schedules."
                    : app.daily.background ? "Closing the window keeps the app running in the tray."
                    : "Closing the window quits the app."
            }
            Note { text: "Ctrl+Q quits the app in any mode." }
        }
        Loader {
            width: parent.width
            active: settings.page === 4
            visible: active
            source: "SportrayReview.qml"
        }
    }
}
