import QtQuick

Item {
    id: following
    property bool agenda: false
    function closeSubview() {
        agenda = false;
        (empty ? emptyAgendaButton : agendaButton).forceActiveFocus(Qt.TabFocusReason);
    }
    readonly property bool hasSubview: agenda
    readonly property string agendaHint: !overview.visible && overview.panel?.summary
        ? qsTr("Daily agenda") + "\n" + overview.panel.summary : qsTr("Daily agenda")
    // Size the matchup against the window so starting or stopping audio
    // only changes how many scores fit below it.
    readonly property real standardHero: Math.max(316, stage.height * 0.34)
    readonly property int slateRows: app.liveMode ? app.session.following.length : 3
    readonly property real hero: {
        const extra = slateRows === 1 ? 98 : slateRows === 2 ? 48 : 0;
        const minList = slateRows <= 1 ? 132 : 166;
        const available = app.liveMode ? Math.min(height, stage.height - 210) : height;
        return Math.max(260, Math.min(520, standardHero + extra, available - minList));
    }
    readonly property bool empty: app.liveMode && !app.session.gameId
    readonly property var catalog: app.liveMode ? app.session.catalog : null
    readonly property bool unconfigured: empty && !!catalog && !catalog.favoriteTeams.length
        && !catalog.followedLeagues.length && !Object.keys(catalog.watches).length
        && !filterLeague && !liveOnly
    readonly property string filterLeague: catalog?.followingFilter?.split(":")[0] ?? ""
    readonly property var recoveryLeagues: !empty || !catalog ? [] : filterLeague ? [filterLeague]
        : catalog.enabledLeagues.filter(id => catalog.followingChoices.includes(id))
    readonly property string recovery: recoveryLeagues.length
        ? catalog.recovery(recoveryLeagues, catalog.source.statusByLeague) : ""
    readonly property bool liveOnly: !!catalog?.followingLiveOnly
    readonly property bool showSchedule: !liveOnly && !!catalog && (!catalog.followingFilter || !!catalog.followingTeam)
        && catalog.favoriteTeams.some(id => (!catalog.followingTeam || id === catalog.followingTeam)
            && catalog.enabledLeagues.includes(id.split(":")[0])
            && !app.session.radio.standingsHidden(id.split(":")[0])
            && catalog.source.teamCatalog.some(team => team.id === id))
    function schedule(recent) {
        app.previewId = catalog.followingTeam;
        app.agendaReturn = {overlay: "Schedule", team: app.previewId, page: 0, recent};
        app.overlay = "Schedule";
    }
    component GameAction: ActionKey {
        framed: true
        fill: app.design.surface
        iconSize: app.design.lead
        px: following.width < 1100 ? app.design.body : app.design.action
    }
    // Shade the text over the horizon, but leave the skyline clear above and below.
    Loader {
        active: !following.agenda && (app.welcome || following.unconfigured)
        width: parent.width
        height: following.unconfigured && !app.welcome && overview.visible ? following.hero
            : Math.max(following.hero, parent.height * 0.86)
        sourceComponent: Rectangle {
            gradient: Gradient {
                GradientStop { position: 0; color: "#0009182b" }
                GradientStop { position: 0.35; color: app.design.photoActionShade }
                GradientStop { position: 0.62; color: app.design.photoLabelShade }
                GradientStop { position: 1; color: "#0009182b" }
            }
        }
    }
    Loader {
        active: app.welcome && !following.agenda
        width: parent.width
        height: Math.max(following.hero, parent.height * 0.86)
        sourceComponent: Item {
            Column {
                anchors.centerIn: parent
                width: parent.width - 48
                spacing: 14
                LabelText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Welcome to A Sports App")
                    color: app.mint
                    px: 23
                    bold: true
                    shadow: true
                }
                LabelText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Who do you follow?")
                    px: 48
                    bold: true
                    shadow: true
                }
                LabelText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Choose teams and leagues to see their games here.")
                    px: 22
                    shadow: true
                    wrapMode: Text.Wrap
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14
                    component StartAction: GameAction {
                        Keys.onShortcutOverride: event => {
                            if (event.key === Qt.Key_Space)
                                event.accepted = true;
                        }
                        Keys.onReturnPressed: clicked()
                        Keys.onEnterPressed: clicked()
                    }
                    StartAction {
                        objectName: "welcomeTeams"
                        glyph: "heart"
                        text: qsTr("Choose teams")
                        fill: app.mint
                        ink: "#10263c"
                        onClicked: app.overlay = "Following"
                    }
                    StartAction {
                        objectName: "welcomeRadio"
                        text: qsTr("Find a station")
                        onClicked: app.openStationSearch()
                    }
                    StartAction {
                        objectName: "welcomeDone"
                        text: qsTr("Browse scores")
                        onClicked: app.navigate(1)
                    }
                }
            }
        }
    }
    Column {
        width: parent.width
        visible: !app.welcome && following.empty && !following.agenda
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(8, ((following.unconfigured && !overview.visible ? following.height * 0.86 : following.hero) - height) / 2)
        spacing: 16
        LabelText {
            objectName: "emptyTitle"
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 24
            text: following.unconfigured ? qsTr("Your games will appear here")
                : following.recovery ? (following.recoveryLeagues.some(id => following.catalog.health(id).state === "fresh")
                    ? qsTr("Some scores unavailable") : qsTr("Scores unavailable"))
                : following.liveOnly ? qsTr("No live games in this view")
                : !following.catalog ? "" : following.catalog.followingFilter
                && following.catalog.health(following.catalog.followingFilter.split(":")[0]).state === "fresh"
                ? qsTr("No games for %1").arg(following.catalog.filterLabel(following.catalog.followingFilter))
                : following.catalog.emptyTitle
            px: 48
            shadow: true
            bold: true
            anchors.horizontalCenter: parent.horizontalCenter
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            objectName: "followingFeedStatus"
            text: following.unconfigured ? qsTr("Choose a team or league, or watch a game from Scores.")
                : following.recovery ? following.recovery
                : !following.catalog ? "" : following.catalog.followingFilter
                ? following.catalog.status(following.catalog.followingFilter.split(":")[0]) : following.catalog.summary
            px: app.design.lead
            color: app.design.muted
            shadow: true
        }
        Row {
            visible: following.showSchedule
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            GameAction {
                objectName: "followingUpcoming"
                text: qsTr("Upcoming")
                ink: app.mint
                onClicked: following.schedule(false)
            }
            GameAction {
                objectName: "followingRecent"
                text: qsTr("Recent results")
                ink: app.mint
                onClicked: following.schedule(true)
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            scale: Math.min(1, (following.width - 8) / Math.max(1, implicitWidth))
            GameAction {
                visible: following.unconfigured
                objectName: "emptyChooseTeams"
                text: qsTr("Choose teams")
                glyph: "heart"
                fill: app.mint
                ink: app.design.ink
                onClicked: app.overlay = "Following"
            }
            GameAction {
                visible: following.liveOnly
                objectName: "clearFollowingLive"
                text: qsTr("Show all")
                ink: app.mint
                onClicked: following.catalog.followingLiveOnly = false
            }
            GameAction {
                id: emptyAgendaButton
                objectName: "emptyDailyAgenda"
                hint: following.agendaHint
                text: qsTr("Daily agenda")
                ink: app.mint
                onClicked: following.agenda = true
            }
            ActionKey {
                visible: !!following.recovery
                glyph: "refresh"
                text: "Retry"
                framed: true
                onClicked: app.session.catalog.source.refresh()
            }
            ActionKey {
                visible: app.liveMode && !following.unconfigured && !!app.session.catalog.enabledLeagues.length && !app.session.catalog.waiting && !following.recovery
                text: "Next day"
                framed: true
                onClicked: {
                    app.agendaOrigin = null;
                    app.session.catalog.moveDay(1);
                }
            }
            ActionKey {
                framed: true
                text: "Browse scores"
                onClicked: app.navigate(1)
            }
            ActionKey {
                framed: true
                glyph: "play"
                text: "Open Radio"
                onClicked: app.navigate(3)
            }
        }
    }
    GameAction {
        id: liveButton
        objectName: "followingLiveOnly"
        anchors.right: parent.right
        y: 4
        height: 38
        px: app.design.caption
        visible: app.liveMode && !app.welcome && !following.agenda && !following.empty
        enabled: !app.session.followingProtected
        opacity: enabled ? 1 : 0.5
        text: enabled ? qsTr("Live only (%1)").arg(app.session.followingLive.length) : qsTr("Live only")
        hint: enabled ? text : qsTr("Reveal protected scores to filter live games")
        Accessible.role: Accessible.CheckBox
        Accessible.checked: following.liveOnly
        ink: following.liveOnly ? "#10263c" : "white"
        fill: following.liveOnly ? app.mint : app.design.surface
        onClicked: following.catalog.followingLiveOnly = !following.liveOnly
    }
    Item {
        id: matchup
        visible: !app.welcome && !following.empty && !following.agenda
        width: parent.width
        height: following.hero
        readonly property var game: app.session.game
        readonly property bool fresh: app.liveMode && !app.session.hiddenScore && !game.stale
        readonly property bool upcoming: fresh && game.status === "scheduled"
        readonly property bool inPlay: fresh && !!game.live
        // Basketball's normalized clock supersedes the provider clock. Other
        // leagues use this field for extra context such as runners or possession.
        readonly property string liveText: inPlay ? game.liveDetail || "" : ""
        readonly property bool clockOverride: !!liveText && ["NBA", "MENS-COLLEGE-BASKETBALL"].includes(game.league)
        readonly property real teamWidth: Math.min(width * 0.294, 460)
        readonly property real centerWidth: 2 * teamOffset - teamWidth - 20
        // A fallback font can be wider than the design face. Move the badges
        // only as far as needed, keeping the full team labels inside the page.
        readonly property real badgeGap: width < 1000 ? 36 : 56
        readonly property real teamOffset: Math.min(width * 0.33, 448,
            Math.max(width * 0.295, (venueMetrics.advanceWidth + 4 + markSize + badgeGap) / 2))
        TextMetrics {
            id: venueMetrics
            font.family: app.typeface
            font.pixelSize: venueRow.minimumPixelSize
            text: venueRow.text
        }
        // Long TV listings need clear space on both sides even at minimum width.
        readonly property real markSize: Math.max(76, Math.min(width < 1000 ? 120 : 178,
            height * 0.37, markBottom - 56, width * 0.66 - venueMetrics.advanceWidth - badgeGap - 4))
        readonly property real markBottom: Math.min(height * 0.575, height - 114)
        // Shade the busy skyline behind the small type without dimming the sky.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: stage.width
            y: venueRow.y - 0.20 * matchup.height
            height: matchup.height - y
            gradient: Gradient {
                GradientStop { position: 0; color: "#00081324" }
                GradientStop { position: 0.34; color: app.design.photoLabelShade }
                GradientStop { position: 0.75; color: app.design.photoActionShade }
                GradientStop { position: 1; color: "#00081324" }
            }
        }
        GameAction {
            id: agendaButton
            objectName: "openDailyAgenda"
            visible: app.liveMode
            height: 38
            y: 4
            px: app.design.caption
            text: qsTr("Daily agenda")
            hint: following.agendaHint
            onClicked: following.agenda = true
        }
        // Keep the time and league legible against bright skies without
        // tinting the rest of the photograph or enlarging the header.
        ControlSurface {
            anchors.centerIn: matchStatus
            height: matchStatus.height + 4
            width: matchStatus.width + 28
            color: app.design.surface
            outlined: false
        }
        Row {
            id: matchStatus
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            height: 38
            spacing: app.design.inset
            LabelText {
                objectName: "heroLeague"
                anchors.verticalCenter: parent.verticalCenter
                text: app.liveMode ? app.session.catalog.leagueName(matchup.game.league || "")
                    : app.sampleMode ? qsTr("DEMO") : app.session.hiddenScore ? matchup.game.league
                    : matchup.game.score ? qsTr("LIVE") : qsTr("UPCOMING")
                color: matchup.inPlay ? app.design.muted : app.mint
                shadow: true
                px: app.design.action
                bold: true
            }
            Rectangle {
                objectName: "heroLive"
                visible: matchup.inPlay
                anchors.verticalCenter: parent.verticalCenter
                width: liveLabel.implicitWidth + 22
                height: 30
                radius: 8
                color: app.mint
                LabelText {
                    id: liveLabel
                    anchors.centerIn: parent
                    text: qsTr("LIVE")
                    px: app.design.caption
                    bold: true
                    color: app.design.ink
                }
            }
            Glyph {
                visible: app.session.hiddenScore
                name: "hide"
                width: 23
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                objectName: matchup.upcoming ? "heroDate" : "heroDetail"
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const game = matchup.game;
                    if (app.session.hiddenScore)
                        return "·   " + qsTr("Score protected");
                    if (matchup.upcoming)
                        return game.start ? "·   " + Qt.formatDate(new Date(game.start), "ddd, MMM d") : "";
                    const detail = app.liveMode && game.stale ? app.session.catalog.status(game.league.toLowerCase(), false)
                        : matchup.clockOverride ? matchup.liveText : game.detail || game.time;
                    return detail ? "·   " + detail : "";
                }
                width: Math.min(implicitWidth, app.liveMode ? Math.max(60,
                    matchup.width - 2 * (Math.max(agendaButton.width, liveButton.width) + 26) - x) : 650)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: app.design.caption
                px: app.design.section
                shadow: true
            }
        }
        Repeater {
            model: following.empty ? [] : [app.session.game.a, app.session.game.b]
            Item {
                required property int index
                required property string modelData
                width: matchup.teamWidth
                height: parent.height
                x: parent.width / 2 + (index ? 1 : -1) * matchup.teamOffset - width / 2
                ActionKey {
                    visible: app.liveMode
                    objectName: "heroTeam-" + modelData
                    y: matchup.markBottom - matchup.markSize
                    width: parent.width
                    height: matchup.markSize + 48
                    hint: qsTr("Open %1 team page").arg(app.session.catalog.teams[modelData]?.name ?? modelData)
                    onClicked: app.openTeam(modelData)
                }
                TeamMark {
                    objectName: "heroMark-" + modelData
                    height: matchup.markSize
                    width: height
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: matchup.markBottom - height
                    teamId: modelData
                }
                LabelText {
                    objectName: "heroName-" + modelData
                    y: matchup.markBottom + app.design.inset
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    px: app.design.title
                    bold: true
                    shadow: true
                    text: app.session.catalog.teams[modelData]?.name || ""
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: app.design.action
                }
            }
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 48
            height: venueRow.y - y - 6
            width: Math.min(venueRow.width, 560)
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.Fit
            minimumPixelSize: 36
            px: Math.min(matchup.upcoming ? app.design.featuredTime : app.design.featuredScore, parent.height * 0.34)
            prominent: true
            shadow: true
            objectName: matchup.upcoming ? "heroDetail" : "heroScore"
            text: matchup.upcoming ? matchup.game.detail : matchup.game.score ? (app.session.hiddenScore ? "• – •" : matchup.game.score) : "vs"
        }
        LabelText {
            objectName: matchup.upcoming ? "heroScore" : "heroSituation"
            visible: !!text
            anchors.horizontalCenter: parent.horizontalCenter
            y: matchup.markBottom + app.design.inset
            width: matchup.centerWidth
            height: 36
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: app.design.caption
            px: app.design.action
            bold: true
            color: matchup.upcoming ? app.design.muted : app.mint
            shadow: true
            text: matchup.upcoming ? qsTr("vs") : matchup.clockOverride ? "" : matchup.liveText
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            id: venueRow
            objectName: "heroVenue"
            // Use the space between badges, above even the longest team names.
            y: parent.markBottom - height - app.design.inset
            width: 2 * parent.teamOffset - parent.markSize - parent.badgeGap
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 17
            horizontalAlignment: Text.AlignHCenter
            text: app.liveMode ? [app.session.game.venue, app.session.game.tv ? "TV  " + app.session.game.tv : ""].filter(Boolean).join("   ·   ") : app.session.game.venue
            px: app.design.lead
            color: app.design.muted
            shadow: true
        }
        Row {
            objectName: "matchupActions"
            scale: Math.min(1, (parent.width - 8) / Math.max(1, implicitWidth))
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: following.width < 1100 ? app.design.inset : 18
            // Split spare height between the team labels and the next panel.
            y: parent.height - height - Math.max(10, Math.min(52, (parent.height - parent.markBottom - 50 - height) / 2))
            ActionKey {
                id: listen
                objectName: "listenGame"
                readonly property var radio: app.session.radio
                readonly property string gameId: app.session.gameId
                readonly property var game: app.liveMode ? radio.games[gameId] : null
                readonly property var report: game ? radio.report(gameId) : null
                readonly property bool paired: !!gameId && gameId === radio.linkedId
                visible: !!report?.feeds.length || paired
                px: following.width < 1100 ? app.design.body : app.design.action
                iconSize: app.design.lead
                glyph: paired ? "bars" : "play"
                fill: app.mint
                ink: app.design.ink
                framed: true
                width: Math.min(implicitWidth, following.width < 1100 ? 225 : 350)
                emphatic: true
                text: paired ? qsTr("Listening on %1").arg(app.session.station.shortName) : qsTr("Listen")
                hint: paired ? "Change station preferences for this game"
                    : report?.summary ?? ""
                onClicked: paired ? radio.preferences(gameId) : radio.openBroadcasts(gameId)
            }
            GameAction {
                visible: app.liveMode
                objectName: "heroGameDay"
                glyph: "pulse"
                emphatic: !listen.visible
                text: qsTr("Game day")
                hint: qsTr("Game day · Plays, stats and game radio")
                fill: listen.visible ? app.design.surface : app.mint
                ink: listen.visible ? app.design.text : app.design.ink
                onClicked: app.openGameDay(app.session.gameId)
            }
            // The broadcast and Game day lead. Group the lower-priority
            // controls without losing individual keyboard or hover targets.
            ControlSurface {
                visible: app.liveMode || !!app.session.game.score
                objectName: "matchupTools"
                width: toggles.implicitWidth
                height: toggles.implicitHeight
                color: app.design.surface
                radius: app.design.controlRadius
                Row {
                    id: toggles
                    component Divider: Rectangle {
                        width: 1
                        height: 24
                        y: 12
                        color: app.design.divider
                    }
                    ActionKey {
                        visible: app.liveMode
                        text: qsTr("Details")
                        hint: qsTr("Game details · Broadcasts, reminders and recording")
                        objectName: "heroDetails"
                        px: app.design.body
                        width: implicitWidth + 20
                        onClicked: {
                            app.previewId = app.session.gameId;
                            app.overlay = "Details";
                        }
                    }
                    Divider { visible: app.liveMode }
                    ActionKey {
                        id: privacy
                        iconSize: app.design.lead
                        visible: app.liveMode || !!app.session.game.score
                        objectName: "hideScore"
                        glyph: app.session.hiddenScore ? "eye" : "hide"
                        ink: app.session.hiddenScore ? app.mint : app.design.text
                        hint: app.session.hiddenScore ? (app.liveMode ? qsTr("Reveal score") : qsTr("Show score")) : qsTr("Hide score")
                        text: !app.liveMode || app.session.hiddenScore || following.width >= 1150 ? hint : ""
                        px: app.design.body
                        width: implicitWidth + 16
                        onClicked: app.session.toggleScore()
                    }
                    Divider { visible: privacy.visible && star.visible }
                    ActionKey {
                        id: star
                        iconSize: app.design.lead
                        px: app.design.body
                        visible: app.liveMode && !app.session.hiddenScore && app.session.catalog.canWatch(app.session.gameId)
                        readonly property bool watching: app.liveMode && !!app.session.catalog.watches[app.session.gameId]
                        objectName: "watchGame"
                        glyph: watching ? "watched" : "watch"
                        ink: watching ? app.mint : app.design.text
                        text: following.width >= 1100 ? (watching ? qsTr("Watching") : qsTr("Watch")) : ""
                        width: text ? implicitWidth + 18 : 58
                        hint: watching ? qsTr("Remove from Following") : qsTr("Watch game · Add to Following")
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: watching
                        onClicked: app.session.catalog.watch(app.session.gameId)
                    }
                }
            }
            GameAction {
                visible: app.liveMode && app.session.catalog.pinned === app.session.gameId
                px: app.design.body
                text: "Auto-select"
                hint: "Return to automatic game selection"
                objectName: "automatic"
                onClicked: app.session.catalog.feature("")
            }
            GameAction {
                visible: !app.sampleMode && !app.liveMode
                dot: true
                text: app.session.player.recordStart < 0 ? "Record" : "Stop  " + app.clock(app.session.player.elapsed - app.session.player.recordStart)
                onClicked: app.session.player.record(app.session.stationId)
                hint: "Simulate recording " + app.session.station.name
            }
        }
    }
    Loader {
        id: overview
        readonly property FollowingOverview panel: item as FollowingOverview
        active: app.liveMode && !app.welcome
        width: parent.width
        y: following.agenda ? 0 : following.hero
        // Preserve the date picker, filters and at least one full score row.
        readonly property bool fits: following.height - following.hero >= 66 + (following.slateRows <= 1 ? 86 : 180)
        visible: active && !!panel?.count && (fits || following.agenda)
        sourceComponent: FollowingOverview {}
    }
    Component {
        id: liveScores
        Item {
            LiveList {
                width: parent.width
                height: Math.min(parent.height, preferredHeight)
            }
        }
    }
    Component { id: sampleScores; GameList {} }
    Loader {
        active: !app.welcome && !following.unconfigured
        sourceComponent: app.liveMode ? liveScores : sampleScores
        objectName: "followingScores"
        visible: active && !following.agenda
        width: parent.width
        y: following.hero + (overview.visible ? overview.height + 8 : 0)
        height: parent.height - y
    }
    Loader {
        anchors.fill: parent
        anchors.topMargin: overview.visible ? overview.height + 8 : 0
        active: following.agenda
        sourceComponent: GlassCard {
            DailyAgenda {
                anchors.fill: parent
                anchors.margins: 20
                onClosed: following.closeSubview()
            }
        }
    }
}
