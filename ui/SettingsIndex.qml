pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: settings
    title: qsTr("Settings")
    panelWidth: 906
    // Reserve the search position, but scroll only over real results. Optional
    // migration and diagnostic entries must remain reachable at any height.
    reservedHeight: 680 + (app.appUpdater ? 42 : 0) + (app.migration ? 84 : 0)
    panelHeight: Math.max(245, Math.ceil(columns.implicitHeight) + 118)
    readonly property var words: app.settingsQuery.toLowerCase().split(/[\s&.,/–-]+/).filter(word => word && word !== "and")
    readonly property var results: leftColumn.entries.concat(rightColumn.entries)
    property TextField search

    function focusSearch() {
        search.forceActiveFocus(Qt.ShortcutFocusReason);
        search.selectAll();
    }
    function move(current, step) {
        const target = !current && step < 0 ? results[results.length - 1] : results[results.indexOf(current) + step];
        if (target)
            target.forceActiveFocus(Qt.TabFocusReason);
        else
            focusSearch();
    }

    Component.onCompleted: Qt.callLater(function () {
        const origin = results.find(entry => entry.objectName === app.settingsOrigin);
        if (origin)
            origin.forceActiveFocus(Qt.TabFocusReason);
        else
            focusSearch();
    })

    Shortcut {
        sequence: "Ctrl+F"
        onActivated: settings.focusSearch()
    }

    customHeading: Item {
        LabelText {
            text: settings.title
            bold: true
            px: app.design.title
            height: parent.height
        }
        TextField {
            id: field
            objectName: "searchSettings"
            anchors.right: parent.right
            anchors.rightMargin: app.design.inset
            anchors.verticalCenter: parent.verticalCenter
            width: 512
            height: app.design.controlHeight
            leftPadding: 44
            rightPadding: 52
            color: app.design.text
            font.family: app.typeface
            font.pixelSize: app.design.action
            placeholderText: qsTr("Search settings")
            placeholderTextColor: app.design.muted
            Accessible.name: placeholderText
            selectByMouse: true
            text: app.settingsQuery
            onTextEdited: app.settingsQuery = text
            Component.onCompleted: settings.search = field
            Keys.onUpPressed: settings.move(null, -1)
            Keys.onDownPressed: settings.move(null, 1)
            onAccepted: {
                const first = settings.results[0];
                if (first && settings.words.length && first.link)
                    first.clicked();
                else
                    settings.move(null, 1);
            }
            background: ControlSurface { focused: field.activeFocus }
            Glyph {
                name: "search"
                ink: app.design.muted
                width: app.design.lead
                height: width
                x: 13
                anchors.verticalCenter: parent.verticalCenter
            }
            ActionKey {
                objectName: "clearSettingsSearch"
                visible: !!field.text
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 42
                glyph: "close"
                iconSize: app.design.body
                hint: qsTr("Clear search")
                onClicked: {
                    app.settingsQuery = "";
                    settings.focusSearch();
                }
            }
        }
    }

    component SectionColumn: Column {
        readonly property var entries: Array.from(children).reduce((items, group) => items.concat(group.entries), [])
        visible: entries.length > 0
        width: leftColumn.entries.length && rightColumn.entries.length ? (columns.width - columns.spacing) / 2 : columns.width
        spacing: 2 * app.design.gap
    }
    component Group: Column {
        required property string heading
        readonly property var entries: Array.from(children).filter(child => child instanceof Entry && child.matches)
        visible: entries.length > 0
        width: parent.width
        spacing: 1
        LabelText {
            x: app.design.gap
            height: 34
            text: parent.heading
            color: app.mint
            bold: true
            px: app.design.lead
        }
        Rectangle { width: parent.width; height: 1.25; color: app.divider }
    }
    component Entry: ActionKey {
        id: entry
        required property string caption
        required property string keywords
        property string value: ""
        property string summary: ""
        property string panel: ""
        property int page: 0
        property bool available: true
        readonly property bool link: !!panel
        readonly property bool matches: {
            if (!available)
                return false;
            const terms = [parent.heading, caption, keywords, summary, value].join(" ").toLowerCase();
            return settings.words.every(word => terms.includes(word));
        }
        visible: matches
        readonly property bool expanded: settings.words.length > 0 && !!summary
        height: expanded ? summaryText.y + summaryText.implicitHeight + app.design.gap : 40
        fill: settings.search?.activeFocus && settings.words.length && settings.results[0] === entry
              ? app.accentFill(0x25, "#253fcfbd") : "transparent"
        width: parent.width
        hint: caption + (value ? " · " + value : "")
        Keys.onUpPressed: settings.move(entry, -1)
        Keys.onDownPressed: settings.move(entry, 1)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onClicked: {
            if (panel === "Recorder")
                app.dvr.problem = "";
            if (link)
                app.openSetting(panel, objectName, page);
        }
        LabelText {
            x: app.design.gap
            height: entry.expanded ? 36 : parent.height
            width: detail.x - 16
            text: entry.caption
            px: app.design.action
        }
        LabelText {
            id: summaryText
            visible: entry.expanded
            x: app.design.gap
            y: 34
            width: entry.width - 16
            wrapMode: Text.Wrap
            text: entry.summary
            color: app.design.muted
            px: app.design.caption
        }
        LabelText {
            id: detail
            anchors.right: parent.right
            anchors.rightMargin: entry.link ? 34 : 10
            height: entry.expanded ? 36 : parent.height
            text: entry.value
            color: entry.link || entry.value === qsTr("Off") ? app.design.muted : app.mint
            px: app.design.body
        }
        Glyph {
            visible: entry.link
            anchors.right: parent.right
            anchors.rightMargin: app.design.gap
            anchors.verticalCenter: detail.verticalCenter
            width: app.design.body
            height: width
            name: "right"
            ink: app.design.muted
        }
    }

    LabelText {
        objectName: "noSettingsResults"
        visible: !settings.results.length
        width: parent.width
        height: 112
        horizontalAlignment: Text.AlignHCenter
        text: qsTr("No settings found. Try “timer”, “ticker” or “backup”.")
        px: app.design.lead
    }
    Row {
        id: columns
        width: parent.width
        spacing: 2 * app.design.padding
        SectionColumn {
            id: leftColumn
            Group {
                heading: qsTr("Appearance")
                Entry {
                    objectName: "backgroundSettings"
                    caption: qsTr("Background")
                    summary: qsTr("Scene colors and treatments")
                    keywords: "display scenery scenes artwork wallpaper cities color treatment dusk sepia"
                    value: app.session.treatmentLabel
                    panel: "Background"
                }
                Entry {
                    objectName: "settingsPersonalization"
                    caption: qsTr("Personalization")
                    summary: qsTr("Launch screen, density and compact mode")
                    keywords: "display startup launch home screen page window compact stay on top density spacing score rows favorites order reset defaults comfortable standard last view full first"
                    panel: "Personalization"
                }
                Entry {
                    objectName: "option0"
                    caption: qsTr("High contrast")
                    keywords: "display accessibility readability"
                    value: app.highContrast ? qsTr("On") : qsTr("Off")
                    onClicked: app.session.toggleContrast()
                }
                Entry {
                    objectName: "option1"
                    caption: qsTr("Motion")
                    keywords: "display accessibility animation reduce movement"
                    value: app.motion ? qsTr("On") : qsTr("Off")
                    onClicked: app.session.toggleMotion()
                }
                Entry {
                    objectName: "omarchyAccent"
                    available: !!app.desktopAccent
                    readonly property bool following: !!app.profile?.settings.omarchyAccent
                    caption: qsTr("Omarchy accent")
                    keywords: "desktop theme colors colours"
                    value: !following ? qsTr("Off") : app.desktopAccent?.available ? qsTr("On") : qsTr("Waiting for theme")
                    onClicked: app.session.save({omarchyAccent: !following})
                }
            }
            Group {
                heading: qsTr("Scores & following")
                Entry {
                    objectName: "settingsTeams"
                    caption: qsTr("Teams & leagues")
                    summary: qsTr("Choose sports and reorder favorites")
                    keywords: "sports favorite favorites favourite favourites clubs order reorder manage"
                    panel: "Following"
                }
                Entry {
                    objectName: "spoilerMode"
                    caption: qsTr("Hide all scores")
                    keywords: "spoilers protect privacy mask results"
                    value: app.session.radio.spoilerMode ? qsTr("On") : qsTr("Off")
                    onClicked: app.session.radio.toggleSpoilerMode()
                }
            }
            Group {
                heading: qsTr("Game alerts")
                Entry {
                    objectName: "dailySettings"
                    caption: qsTr("Alerts & reminders")
                    summary: qsTr("Game events, quiet hours and snooze")
                    keywords: "notifications quiet hours snooze do not disturb mute desktop pregame starts scores close finals test send delivery in app changes games minutes resume"
                    value: app.daily.snoozed ? qsTr("Snoozed") : app.daily.alerts ? qsTr("Alerts on") : qsTr("Alerts off")
                    panel: "Daily"
                }
                Entry {
                    objectName: "settingsTeamAlerts"
                    caption: qsTr("Team alerts")
                    summary: qsTr("Customize events for each favorite")
                    keywords: "notifications customize favorite overrides pregame reminders scores starts close finals changes games default minutes"
                    panel: "Daily"
                    page: 1
                }
                Entry {
                    objectName: "openNotifications"
                    caption: qsTr("Notification center")
                    summary: qsTr("Review recent game alerts")
                    keywords: "notifications history notices inbox missed"
                    value: String(app.gameAlerts.notices.rows.length)
                    panel: "Notifications"
                }
            }
        }
        SectionColumn {
            id: rightColumn
            Group {
                heading: qsTr("Audio")
                Entry {
                    objectName: "settingsPlayback"
                    caption: qsTr("Rewind & sleep timer")
                    summary: qsTr("Radio buffer, timer and game links")
                    keywords: "listening options playback history buffer live only radio pause minutes duration custom game day context broadcast"
                    panel: "Playback"
                }
                Entry {
                    objectName: "settingsOutputs"
                    caption: qsTr("Output & delay")
                    summary: qsTr("Connect speakers and sync radio audio")
                    keywords: "listening speakers headphones devices bluetooth cast chromecast sonos airplay pair sync latency reconnect saved radio"
                    value: (app.outputs.delayMs / 1000).toFixed(1) + " s"
                    panel: "Outputs"
                }
                Entry {
                    objectName: "settingsHealth"
                    caption: qsTr("Station health")
                    summary: qsTr("Test streams and review failures")
                    keywords: "stations radio streams test check failures issues feeds automatic"
                    value: app.stationHealth.automatic ? qsTr("Auto") : qsTr("Manual")
                    panel: "Health"
                }
            }
            Group {
                heading: qsTr("Recording")
                Entry {
                    objectName: "settingsRecorder"
                    caption: qsTr("Recorder & storage")
                    summary: qsTr("Login, limits and metadata backups")
                    keywords: "settings dvr library scheduled capture duration folder disk space cap reserve back up restore background service sleep protection notifications alerts prevent simultaneous recordings keep free default minutes starts finishes missed cleanup retention protect spoilers catch-up"
                    panel: "Recorder"
                }
            }
            Group {
                heading: qsTr("Desktop")
                Entry {
                    objectName: "settingsTicker"
                    caption: qsTr("Score ticker")
                    summary: qsTr("Screen edge, scroll speed and pause")
                    keywords: "scroll speed pause edge position top bottom display games slow normal fast show scrolling"
                    panel: "Daily"
                    page: 2
                }
                Entry {
                    objectName: "settingsDesktop"
                    caption: qsTr("Tray & closing behavior")
                    summary: qsTr("Keep the app running or exit on close")
                    keywords: "system tray close quit exit background keep if busy window behaviour always use"
                    panel: "Daily"
                    page: 3
                }
            }
            Group {
                heading: qsTr("Data & support")
                Entry {
                    available: !!app.profile
                    objectName: "settingsProfileBackups"
                    caption: qsTr("Profile backups")
                    summary: qsTr("Restore favorites, stations and settings")
                    keywords: "backup restore recover preferences favorites teams stations"
                    panel: "ProfileBackups"
                }
                Entry {
                    available: !!app.migration
                    objectName: "importData"
                    caption: qsTr("Import from Sportray & Yakker")
                    keywords: "migration transfer radio teams stations favorites"
                    panel: "Import"
                }
                Entry {
                    available: !!app.migration
                    objectName: "settingsSportray"
                    caption: qsTr("Review Sportray settings")
                    keywords: "earlier imports unclaimed preferences"
                    panel: "Daily"
                    page: 4
                }
                Entry {
                    available: !!app.appUpdater
                    objectName: "settingsUpdates"
                    caption: qsTr("App updates")
                    summary: qsTr("Version, daily checks and downloads")
                    keywords: "about software install release upgrade automatic restart"
                    value: app.appUpdater?.state === "staged" ? qsTr("Downloaded")
                        : app.updateNotice ? qsTr("Available") : app.appUpdater?.version ?? ""
                    panel: "Updates"
                }
                Entry {
                    objectName: "openShortcuts"
                    caption: qsTr("Keyboard shortcuts")
                    keywords: "keys hotkeys bindings controls help"
                    value: "F1"
                    panel: "Shortcuts"
                }
                Entry {
                    available: !!app.desktopService
                    objectName: "openDiagnostics"
                    caption: qsTr("Diagnostics")
                    keywords: "status report export troubleshooting help"
                    panel: "Diagnostics"
                }
            }
        }
    }
}
