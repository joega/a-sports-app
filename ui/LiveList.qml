import QtQuick
import QtQuick.Controls.Basic
import "../scores/model/ScoreChangePresentation.js" as Changes

GlassCard {
    id: panel
    property bool allGames: false
    readonly property var dataSource: app.session.catalog
    property string selectedLeague: ""
    readonly property string league: dataSource.enabledLeagues.includes(selectedLeague) ? selectedLeague : ""
    property var board: null
    readonly property var rows: board ? board.rows : app.session.radio.rows
    readonly property var ids: board ? board.ids : allGames ? dataSource.allGames : dataSource.following
    readonly property bool masked: app.session.radio.spoilerMode || ids.some(id => rows[id]?.masked)
    property bool liveOnly: false
    onMaskedChanged: if (masked) liveOnly = false
    readonly property string query: search.text.trim().toLowerCase()
    function matches(id) {
        const team = dataSource.teams[id];
        return ((team?.name ?? "") + " " + (team?.code ?? "")).toLowerCase().includes(query);
    }
    // A new clock or score should update the existing delegate, keeping its
    // keyboard focus, scroll position and change baseline intact.
    readonly property string keys: JSON.stringify(ids.filter(id => {
        const g = rows[id];
        return g && (!league || id.startsWith(league + ":"))
            && (!liveOnly || masked || (g.live && !g.stale))
            && (!query || matches(g.a) || matches(g.b));
    }))
    readonly property var gameIds: JSON.parse(keys)
    function open(id, details) {
        if (!id)
            return;
        if (board && app.overlay) {
            app.restoreMain();
            app.notify("Close the current dialog to open another game.");
        } else if (board) {
            app.openLiveGame(id, board.dateKey, details);
        } else if (details) {
            app.previewId = id;
            app.overlay = "Details";
        } else {
            app.chooseGame(id);
        }
    }
    function focusRow(index) {
        if (!games.count)
            return;
        games.currentIndex = Math.min(Math.max(index, 0), games.count - 1);
        games.positionViewAtIndex(games.currentIndex, ListView.Contain);
        games.currentItem?.focusKey();
    }
    function moveDay(offset) {
        if (board) {
            board.moveDay(offset);
        } else {
            app.agendaOrigin = null;
            dataSource.moveDay(offset);
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: panel.allGames && panel.visible && (!!panel.board || !app.overlay)
        onActivated: {
            search.forceActiveFocus(Qt.ShortcutFocusReason);
            search.selectAll();
        }
    }
    Shortcut {
        sequence: "Down"
        enabled: panel.visible && panel.enabled && games.count > 0 && !games.activeFocus && !search.activeFocus
            && (!!panel.board || !app.overlay)
        onActivated: panel.focusRow(games.currentIndex)
    }
    readonly property int topInset: allGames ? 132 : 71
    LabelText {
        x: 28
        height: 70
        px: 31
        bold: true
        text: panel.board ? "All scores" : panel.allGames ? "Games" : "Following"
    }
    ActionKey {
        visible: !panel.board
        objectName: "manageTeams"
        x: 218
        y: 11
        glyph: "heart"
        text: "Teams"
        px: 21
        ink: app.mint
        onClicked: app.overlay = "Following"
    }
    LabelText {
        x: panel.board ? 232 : 380
        width: Math.max(0, days.x - x - 12)
        height: 70
        color: (panel.board ? panel.board.unavailable : panel.dataSource.unavailable) ? "#ffcf9a" : "#dce5f2"
        px: 19
        text: panel.board ? panel.board.summary : panel.league ? panel.dataSource.status(panel.league) : panel.dataSource.summary
        objectName: "leagueStatus"
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 16
    }
    Row {
        id: days
        anchors.right: parent.right
        anchors.rightMargin: 22
        y: 11
        spacing: 8
        ActionKey {
            visible: !panel.board && !!app.agendaOrigin
            objectName: "backToAgenda"
            text: "Back to agenda"
            glyph: "left"
            ink: app.mint
            px: 20
            onClicked: app.backToAgenda()
        }
        ActionKey {
            visible: !panel.board
            text: "Calendar"
            objectName: "openCalendar"
            px: 20
            onClicked: app.overlay = "Calendar"
        }
        ActionKey {
            glyph: "left"
            objectName: "previousDay"
            hint: "Previous day"
            onClicked: panel.moveDay(-1)
        }
        ActionKey {
            text: panel.board ? panel.board.dayLabel : panel.dataSource.dayLabel
            hint: "Return to today"
            objectName: "today"
            onClicked: panel.moveDay(0)
        }
        ActionKey {
            glyph: "right"
            hint: "Next day"
            objectName: "nextDay"
            onClicked: panel.moveDay(1)
        }
    }
    Row {
        visible: panel.allGames
        x: 26
        y: 74
        spacing: 7
        Repeater {
            model: panel.allGames ? [""].concat(panel.dataSource.enabledLeagues) : []
            ActionKey {
                required property string modelData
                objectName: "filter-" + modelData
                readonly property bool selected: modelData === panel.league
                fill: selected ? "#343ab49e" : "transparent"
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                text: modelData ? panel.dataSource.leagueName(modelData) : "All leagues"
                px: panel.dataSource.enabledLeagues.length > 6 ? 18 : 19
                width: Math.max(61, implicitWidth + 12)
                ink: selected ? app.mint : "#ebf3ff"
                onClicked: panel.selectedLeague = modelData
            }
        }
    }
    Row {
        visible: panel.allGames
        anchors.right: parent.right
        anchors.rightMargin: 25
        y: 74
        spacing: 12
        ActionKey {
            id: live
            objectName: "liveOnly"
            text: "Live only"
            hint: panel.masked ? "Reveal protected scores to filter live games" : "Show live games only"
            framed: true
            px: 19
            enabled: !panel.masked
            opacity: enabled ? 1 : 0.5
            Accessible.role: Accessible.CheckBox
            Accessible.checked: panel.liveOnly
            ink: panel.liveOnly ? "#10263c" : "white"
            fill: panel.liveOnly ? app.mint : "transparent"
            onClicked: panel.liveOnly = !panel.liveOnly
        }
        TextField {
            id: search
            objectName: "searchScores"
            width: 232
            height: 48
            placeholderText: "Find team   Ctrl+F"
            color: "white"
            font.family: app.typeface
            font.pixelSize: 19
            placeholderTextColor: "#c4d5e2"
            leftPadding: 14
            rightPadding: 44
            background: Rectangle {
                radius: 13
                color: "#240a1b30"
                border.color: search.activeFocus ? app.mint : "#7fffffff"
            }
            ActionKey {
                anchors.right: parent.right
                visible: search.text !== ""
                glyph: "close"
                iconSize: 18
                objectName: "clearScoreSearch"
                hint: "Clear team filter"
                onClicked: search.clear()
            }
            Keys.onDownPressed: panel.focusRow(0)
            onAccepted: panel.focusRow(0)
        }
    }
    Rectangle {
        x: 24
        y: panel.topInset - 1
        width: parent.width - 48
        height: 1
        color: "#4affffff"
    }
    LabelText {
        visible: !games.count
        y: panel.topInset
        width: parent.width
        height: parent.height - y - 12
        horizontalAlignment: Text.AlignHCenter
        text: panel.query ? "No teams match this filter" : panel.liveOnly ? "No live games in this view"
            : panel.board ? panel.board.emptyTitle
            : panel.league ? (panel.dataSource.health(panel.league).state === "fresh"
            ? "No games scheduled" : panel.dataSource.status(panel.league)) : panel.allGames || !panel.dataSource.allGames.length ? panel.dataSource.emptyTitle : "Follow teams, a league or a game to see it here."
        color: "#e2ebf5"
    }
    ListView {
        id: games
        objectName: "scoreRows"
        clip: true
        x: 24
        y: panel.topInset
        width: parent.width - 48
        height: parent.height - y - 14
        model: panel.gameIds
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: games.contentHeight > games.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }
        delegate: Item {
            id: row
            required property string modelData
            required property int index
            readonly property var game: panel.rows[modelData] || panel.dataSource.empty
            function focusKey() { select.forceActiveFocus(Qt.TabFocusReason); }
            readonly property bool inView: visible && y + height > games.contentY
                && y < games.contentY + games.height && (panel.board ? panel.board.visible : app.visible && !app.overlay)
            property var previous: null
            property bool initialized: false
            function observe() {
                if (!initialized)
                    return;
                const change = Changes.observe(previous, game.scoreSample, {
                    visible: inView, stale: game.stale, reducedMotion: !app.motion
                });
                previous = change.snapshot;
                if (!previous.eligible)
                    pulse.stop();
                else if (change.awayChanged || change.homeChanged)
                    pulse.restart();
            }
            Component.onCompleted: { initialized = true; observe(); }
            onGameChanged: observe()
            onInViewChanged: observe()
            Connections {
                target: app
                function onMotionChanged() { row.observe(); }
            }
            Timer { id: pulse; interval: 2200 }
            Rectangle {
                objectName: "changed-" + row.modelData
                visible: pulse.running && row.inView && !row.game.masked && !row.game.stale && app.motion
                anchors.fill: parent
                radius: 12
                color: "#327df4d2"
            }
            width: games.width - 12
            height: panel.allGames ? 82 : Math.max(52, Math.min(88, games.height / Math.min(3, Math.max(1, games.count))))
            ActionKey {
                id: select
                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down: panel.focusRow(row.index + 1); break;
                    case Qt.Key_Up: panel.focusRow(row.index - 1); break;
                    case Qt.Key_Home: panel.focusRow(0); break;
                    case Qt.Key_End: panel.focusRow(games.count - 1); break;
                    case Qt.Key_PageDown: panel.focusRow(row.index + Math.max(1, Math.floor(games.height / row.height))); break;
                    case Qt.Key_PageUp: panel.focusRow(row.index - Math.max(1, Math.floor(games.height / row.height))); break;
                    case Qt.Key_Return: case Qt.Key_Enter: panel.open(row.modelData, true); break;
                    case Qt.Key_W: if (watch.visible) watch.clicked(); break;
                    case Qt.Key_Left: panel.moveDay(-1); break;
                    case Qt.Key_Right: panel.moveDay(1); break;
                    default: return;
                    }
                    event.accepted = true;
                }
                onActiveFocusChanged: if (activeFocus) games.currentIndex = row.index
                objectName: "game-" + row.modelData
                hint: "Feature " + (panel.dataSource.teams[row.game.a]?.name || "") + " at " + (panel.dataSource.teams[row.game.b]?.name || "")
                width: parent.width - 248
                height: parent.height
                onClicked: panel.open(row.modelData, false)
                LabelText {
                    x: 12
                    width: parent.width * 0.10 - x - 6
                    height: parent.height
                    text: panel.dataSource.leagueName(row.game.league)
                    px: 21
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    color: "#d2ddea"
                }
                Repeater {
                    model: [row.game.a, row.game.b]
                    Item {
                        required property int index
                        required property string modelData
                        x: parent.width * (index ? 0.49 : 0.10)
                        width: parent.width * 0.251
                        height: parent.height
                        TeamMark {
                            id: logo
                            width: Math.min(52, parent.height * 0.82)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            teamId: parent.modelData
                        }
                        LabelText {
                            x: logo.width + 12
                            width: parent.width - x - (outcome.visible ? 32 : 0)
                            height: parent.height
                            text: panel.dataSource.teams[parent.modelData]?.name || ""
                            px: 23
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 17
                        }
                        LabelText {
                            id: outcome
                            objectName: "outcome-" + row.modelData + "-" + parent.index
                            visible: !!text
                            anchors.right: parent.right
                            height: parent.height
                            text: !row.game.result ? "" : !parent.index ? row.game.result : row.game.result === "W" ? "L" : "W"
                            color: text === "W" ? app.mint : "#ffc9b4"
                            bold: true
                            px: 20
                        }
                    }
                }
                LabelText {
                    objectName: "score-" + row.modelData
                    x: parent.width * 0.352
                    width: parent.width * 0.13
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                    horizontalAlignment: Text.AlignHCenter
                    height: parent.height
                    bold: !!row.game.score
                    px: 25
                    text: row.game.score || "vs"
                }
                LabelText {
                    x: parent.width * 0.77
                    width: parent.width * 0.225
                    height: parent.height
                    px: 21
                    color: row.game.stale ? "#ffcf9a" : row.game.live ? app.mint : "white"
                    objectName: "status-" + row.modelData
                    text: row.game.state || ""
                }
            }
            ActionKey {
                anchors.right: parent.right
                anchors.rightMargin: 143
                anchors.verticalCenter: parent.verticalCenter
                objectName: "details-" + row.modelData
                text: "Details"
                px: 20
                width: 98
                onClicked: panel.open(row.modelData, true)
            }
            ActionKey {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                id: watch
                width: 139
                height: 42
                visible: !row.game.masked && panel.dataSource.canWatch(row.modelData, row.game)
                objectName: "watch-" + row.modelData
                readonly property bool watched: !!panel.dataSource.watches[row.modelData]
                ink: watched ? app.mint : "#deeaf8"
                text: watched ? "Watching" : "Watch"
                px: 20
                glyph: watched ? "heart" : "plus"
                iconSize: 19
                onClicked: panel.dataSource.watch(row.modelData, row.game)
            }
            Rectangle {
                width: parent.width
                height: 1
                visible: row.index > 0
                color: "#43ffffff"
            }
        }
    }
}
