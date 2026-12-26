import QtQuick
import "../scores/model/FollowingGames.js" as Following
import "Scenes.js" as Scenes

// A view of the session, with its own date, filters and keyboard selection.
// There is no audio, alert or network service in this window.
Window {
    id: detached
    objectName: "scoreWindow"
    transientParent: null
    title: "A Sports App  ·  " + (following ? qsTr("Following") + " · " + catalog.filterLabel(followingFilter, true)
        : list.league ? catalog.leagueName(list.league) : "Scores") + "  ·  " + dayLabel
    width: Math.max(minimumWidth, Math.min(960, Screen.width * 0.85))
    Component.onCompleted: height = Math.min(gridMode ? catalog.gridWindowHeight : catalog.scoreWindowHeight, Screen.height * 0.82)
    minimumWidth: 660
    // Even with wrapped filters and comfortable density, fit one whole card.
    minimumHeight: gridMode ? Math.max(310, Math.ceil((list.topInset + 244 + 62) * stage.unit)) : 310
    color: "#10263c"
    readonly property var catalog: app.session.catalog
    property string dateKey: ""
    property alias gridMode: list.gridMode
    property alias pinnedOnly: list.pinnedOnly
    property alias leagueFilter: list.selectedLeague
    property bool following: false
    property string followingFilter: ""
    readonly property var choices: catalog.followingChoices
    onChoicesChanged: if (!choices.includes(followingFilter)) followingFilter = ""
    readonly property string dayLabel: !dateKey ? "Today" : Qt.formatDate(catalog.dateFor(dateKey), "ddd, MMM d")
    readonly property string statusKey: dateKey ? JSON.stringify(catalog.source.statuses(false, dateKey)) : ""
    readonly property var statuses: statusKey ? JSON.parse(statusKey) : catalog.source.liveStatusByLeague
    readonly property var slate: catalog.gamesOn(dateKey, statuses)
    readonly property var rows: app.session.radio.project(slate)
    readonly property var ids: {
        const ordered = Object.keys(slate).sort((a, b) => slate[a].start - slate[b].start || a.localeCompare(b));
        if (!following)
            return ordered;
        const followed = Following.selectRows(ordered, slate, catalog.favoriteTeams, catalog.watches, catalog.followedLeagues);
        return followingFilter.includes(":") ? followed.filter(id => slate[id].a === followingFilter || slate[id].b === followingFilter)
            : followed;
    }
    readonly property var selected: list.league ? [list.league] : following
        ? catalog.enabledLeagues.filter(id => choices.includes(id)) : catalog.enabledLeagues
    readonly property int fresh: selected.filter(id => statuses[id]?.state === "fresh").length
    readonly property bool unavailable: selected.some(id => !["fresh", "loading"].includes(statuses[id]?.state))
    readonly property string summary: !selected.length ? (catalog.enabledLeagues.length ? qsTr("No teams or leagues followed") : "No leagues enabled")
        : fresh + " of " + selected.length + " current" + (unavailable ? "  ·  Check provider status" : "")
    readonly property string emptyTitle: !catalog.enabledLeagues.length ? "Enable leagues in the main window"
        : !selected.length ? qsTr("Follow teams, a league or a game in the main window.")
        : unavailable ? "Scores unavailable" : fresh < selected.length ? "Checking scores…" : following ? qsTr("No followed games on this day") : "No games scheduled"
    function moveDay(step) {
        const day = catalog.dateFor(dateKey || catalog.source.today.replace(/-/g, ""));
        day.setDate(day.getDate() + step);
        const key = Qt.formatDate(day, "yyyyMMdd");
        dateKey = !step || key === catalog.source.today.replace(/-/g, "") ? "" : key;
    }
    onClosing: {
        if (visibility === Window.Windowed) {
            if (gridMode)
                catalog.gridWindowHeight = height;
            else
                catalog.scoreWindowHeight = height;
        }
        app.scoreWindows = app.scoreWindows.filter(view => view !== detached);
        detached.destroy();
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: detached.close() }
    Shortcut { sequence: "Ctrl+Z"; enabled: !!detached.catalog.undoAction && !detached.activeFocusItem?.objectName.startsWith("search"); onActivated: detached.catalog.undoLast() }
    SceneBackdrop {
        id: boardPhotos
        objectName: "scoreBackdrop"
        anchors.fill: parent
        motion: app.motion && !app.highContrast && detached.visible && detached.visibility !== Window.Minimized
        treatment: app.session.sceneTreatment
        requested: list.league ? Scenes.resolve(null, null, 1, false, list.league) : "boston"
    }
    Rectangle { anchors.fill: parent; color: boardPhotos.shade("#58081527") }
    Item {
        // Descendant team marks and glyphs use the scale of this scoreboard,
        // independent of the main window switching to compact mode.
        id: stage
        transformOrigin: Item.TopLeft
        readonly property real unit: Math.min(1, detached.width / 960)
        readonly property real ruleWidth: Math.max(1, 1 / (unit * Screen.devicePixelRatio))
        scale: unit
        width: detached.width / scale
        height: detached.height / scale
        LiveList {
            id: list
            board: detached
            allGames: true
            anchors.fill: parent
            anchors.margins: 22
            backdrop: boardPhotos
            radius: 21
            tint: app.highContrast ? "#ef112438" : "#cf102942"
        }
    }
}
