import QtQuick
import QtQuick.Controls.Basic
import "../scores" as Scores
import "../scores/model/GameDetailModel.js" as Details
import "../scores/model/RecentForm.js" as Form

SportsDialog {
    id: detail
    readonly property var catalog: app.session.catalog
    readonly property alias playback: catchUp
    property string preview: ""
    // Preserve the loaded entry until the dialog is destroyed. Returning to
    // the agenda releases the window's shared navigation state immediately.
    property var agenda: null
    Component.onCompleted: {
        preview = app.previewId;
        agenda = app.agendaDetail;
    }
    readonly property var entry: agenda?.game
    readonly property string gameId: !entry ? preview : catalog.agendaGameId(agenda)
    readonly property bool cached: !!entry && !gameId
    readonly property var game: {
        if (entry && radio.standingsHidden(entry.league))
            return catalog.empty;
        if (!entry || !cached)
            return radio.rows[gameId] ?? catalog.empty;
        // A schedule entry can have a date without a confirmed kickoff time.
        const scheduled = entry.timeKnown ? entry : Object.assign({}, entry, {startTime: ""});
        return catalog.row(scheduled, false, {date: agenda.context.date, state: agenda.freshness.stale ? "stale" : "fresh"});
    }
    readonly property bool protectedScore: !game.id || !!game.masked
    readonly property var snapshot: protectedScore ? null : cached ? entry : catalog.source.games.find(g => g.id === gameId)
    readonly property var links: Details.providerLinks(snapshot)
    // A game reveal does not reveal the results of other protected games.
    readonly property bool showHistory: snapshot?.status === "scheduled"
        && ["nhl", "nba"].includes(snapshot.league) && !app.session.radio.standingsHidden(snapshot.league)
    readonly property var records: showHistory ? Details.pregameSeasonRecords(snapshot,
        snapshot.league === "nba" ? catalog.source.standings.table("nba") : null) : null
    readonly property var recent: {
        if (!showHistory)
            return [];
        const schedule = catalog.source.schedule;
        return teams.map(id => Form.project(snapshot, schedule.teamWindow(id),
            catalog.source.nowMs, schedule.freshMs));
    }
    readonly property var teams: [game.a, game.b]
    readonly property var radio: app.session.radio
    readonly property var report: radio.report(gameId)
    property string feedbackStation: ""
    onGameIdChanged: feedbackStation = ""
    onReportChanged: {
        if (feedbackStation && !report.feeds.some(row => row.station === feedbackStation && !row.issue))
            feedbackStation = "";
    }
    readonly property bool canListen: report.feeds.length > 0 && radio.linkedId !== gameId
    readonly property bool showOdds: app.profile?.settings.showOdds ?? false
    function code(side) {
        return catalog.teams[side === "away" ? game.a : game.b]?.code ?? "";
    }
    title: entry && !game.id ? qsTr("Schedule hidden to protect scores") : game.id ? catalog.leagueName(game.league) + "   ·   " + game.detail : "Game no longer on this slate"
    panelWidth: 1000
    // Keep the scroll range inside the active tab, including on short screens.
    panelHeight: Math.min(Math.max(620, stage.height - 40), reports.eligible ? 900 : Math.min(900, content.height + 136))
    property string section: "overview"
    readonly property Scores.GameReport reports: Scores.GameReport {
        scores: detail.catalog.source
        game: detail.snapshot
        day: detail.game.gameDay ?? ""
        section: app.visible ? detail.section : "overview"
        onEligibleChanged: if (!eligible) detail.section = "overview"
    }
    Row {
        id: tabs
        visible: detail.reports.eligible
        width: parent.width
        height: visible ? 66 : 0
        spacing: 6
        Repeater {
            model: [{key:"overview", label:qsTr("Overview")}, {key:"players", label:qsTr("Box score")},
                    {key:"stats", label:qsTr("Team stats")}, {key:"scoring", label:qsTr("Scoring")},
                    {key:"plays", label:qsTr("Play-by-play")}]
            ActionKey {
                required property var modelData
                objectName: "reportTab-" + modelData.key
                width: (tabs.width - tabs.spacing * 4) / 5
                readonly property bool selected: detail.section === modelData.key
                text: modelData.label
                px: 21
                height: 50
                ink: selected ? app.mint : "#ccdeee"
                fill: selected ? app.accentFill(0x30, "#303ab49e") : "transparent"
                Accessible.checked: selected
                onClicked: detail.section = modelData.key
            }
        }
    }
    function scrollPage(direction) {
        const view = section === "overview" ? overview : reportView.item?.scrollView;
        if (!view || view.contentHeight <= view.height)
            return;
        view.cancelFlick();
        const end = view.originY + view.contentHeight - view.height;
        view.contentY = Math.max(view.originY, Math.min(end, view.contentY + direction * view.height * 0.85));
    }
    Shortcut { sequence: "PgUp"; onActivated: detail.scrollPage(-1) }
    Shortcut { sequence: "PgDown"; onActivated: detail.scrollPage(1) }
    Loader {
        id: reportView
        anchors.fill: parent
        anchors.topMargin: tabs.height
        active: detail.reports.eligible && detail.section !== "overview"
        sourceComponent: GameReportView {
            report: detail.reports
            playback: catchUp
            game: detail.game
            teams: detail.teams
        }
    }
    Flickable {
        id: overview
        objectName: "detailOverview"
        visible: detail.section === "overview"
        anchors.fill: parent
        anchors.topMargin: tabs.height
        contentHeight: content.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar {}
        Column {
            id: content
            width: parent.width - 24
            x: 12
            spacing: 18
            LabelText {
                objectName: "agendaDetailSource"
                visible: !!detail.entry && !!detail.game.id
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: detail.cached ? "#ffcf9a" : app.mint
                px: 20
                text: !visible ? "" : [detail.entry.dateKey, detail.cached ? qsTr("Schedule only") : qsTr("Scoreboard"),
                    detail.cached && detail.agenda.freshness.stale ? qsTr("Stale") : "",
                    detail.cached && detail.agenda.freshness.partial ? qsTr("Partial") : "",
                    detail.cached && detail.agenda.freshness.updated ? qsTr("Updated %1").arg(
                        Qt.formatDateTime(new Date(detail.agenda.freshness.updated), "MMM d h:mm AP")) : ""].filter(Boolean).join("   ·   ")
            }
            Item {
                width: parent.width
                height: 178
                visible: !!detail.game.id
                LabelText {
                    objectName: "detailScore"
                    anchors.centerIn: parent
                    text: detail.game.score || "vs"
                    width: parent.width * 0.29
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 32
                    horizontalAlignment: Text.AlignHCenter
                    px: 62
                    bold: true
                }
                Repeater {
                    model: detail.teams
                    ActionKey {
                        id: team
                        required property int index
                        required property string modelData
                        objectName: "teamSchedule-" + modelData
                        width: parent.width * 0.35
                        height: parent.height
                        x: index ? parent.width - width : 0
                        hint: qsTr("Open %1 team page").arg(name.text)
                        onClicked: app.openTeam(modelData)
                        TeamMark {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 8
                            width: 86
                            height: width
                            teamId: team.modelData
                        }
                        LabelText {
                            id: name
                            y: 103
                            width: parent.width
                            text: detail.catalog.teams[team.modelData]?.name ||
                                (team.index ? detail.entry?.homeTeam.name : detail.entry?.awayTeam.name) || team.modelData
                            bold: true
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 16
                        }
                        LabelText {
                            y: 141
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("Team page  ›")
                            color: app.mint
                            px: 19
                        }
                    }
                }
            }
            Item {
                visible: !!detail.game.id
                width: parent.width
                height: 48
                Repeater {
                    model: detail.teams
                    ActionKey {
                        required property int index
                        required property string modelData
                        readonly property bool favorite: detail.catalog.favoriteTeams.includes(modelData)
                        objectName: "detailFavorite-" + modelData
                        x: parent.width * (index ? 0.825 : 0.175) - width / 2
                        text: favorite ? qsTr("Favorited") : qsTr("Favorite")
                        hint: (favorite ? qsTr("Remove %1 from favorites") : qsTr("Add %1 to favorites"))
                            .arg(detail.catalog.teams[modelData]?.name ?? modelData)
                        glyph: favorite ? "heart" : "plus"
                        ink: favorite ? app.mint : "white"
                        px: 20
                        onClicked: detail.catalog.favorite(modelData)
                    }
                }
                ActionKey {
                    readonly property bool watching: !!detail.catalog.watches[detail.gameId]
                    objectName: "detailWatch"
                    anchors.centerIn: parent
                    visible: !detail.cached && !detail.protectedScore && detail.catalog.canWatch(detail.gameId)
                    text: watching ? qsTr("Watching") : qsTr("Watch game")
                    hint: watching ? qsTr("Stop watching this game") : text
                    ink: watching ? app.mint : "white"
                    glyph: watching ? "watched" : "watch"
                    iconSize: 20
                    px: 20
                    onClicked: detail.catalog.watch(detail.gameId)
                }
            }
            LabelText {
                visible: !!detail.game.id
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: [detail.game.venue, detail.game.tv, detail.cached ? "" : detail.catalog.status(detail.game.league.toLowerCase(), false)].filter(Boolean).join("    ·    ")
                px: 20
                color: detail.game.stale ? "#ffcf9a" : "#cad9ea"
            }
            Rectangle {
                visible: !!detail.game.id
                width: parent.width
                height: 1
                color: app.divider
            }
            GamePlayback {
                id: catchUp
                width: parent.width
                gameId: detail.game.id || ""
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!detail.game.id && !detail.cached
                spacing: 14
                ActionKey {
                    objectName: "detailGameDay"
                    text: qsTr("Game day")
                    framed: true
                    ink: app.mint
                    px: 21
                    onClicked: app.openGameDay(detail.gameId)
                }
                ActionKey {
                    objectName: "detailProtection"
                    glyph: detail.protectedScore ? "eye" : "hide"
                    px: 21
                    text: detail.protectedScore ? "Reveal score" : "Hide score"
                    onClicked: app.session.radio.toggleScore(detail.gameId)
                }
                ActionKey {
                    visible: !detail.protectedScore
                    objectName: "toggleOdds"
                    px: 21
                    text: detail.showOdds ? "Odds on" : "Odds off"
                    ink: detail.showOdds ? app.mint : "white"
                    onClicked: detail.catalog.save({showOdds: !detail.showOdds})
                }
                ActionKey {
                    objectName: "recordTeam"
                    visible: app.dvr.available
                    text: "Record by team"
                    px: 21
                    onClicked: app.dvr.openTeams(detail.gameId)
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!detail.game.id && !detail.cached
                spacing: 14
                ActionKey {
                    objectName: "detailListen"
                    visible: detail.canListen
                    text: catchUp.visible ? qsTr("Live radio") : qsTr("Listen")
                    framed: true
                    glyph: "play"
                    px: 20
                    fill: app.mint
                    ink: "#10263c"
                    hint: detail.report.summary
                    onClicked: detail.radio.openBroadcasts(detail.gameId)
                }
                ActionKey {
                    objectName: "gameRadioSettings"
                    text: !detail.canListen && detail.report.missing ? qsTr("Browse stations") : qsTr("Game radio settings")
                    hint: "Set a station for this game or team"
                    framed: true
                    px: 21
                    onClicked: app.session.radio.preferences(detail.gameId)
                }
                ActionKey {
                    visible: app.dvr.available && !catchUp.capturing
                    objectName: "recordGame"
                    px: 21
                    text: "Record game"
                    framed: true
                    dot: true
                    onClicked: app.dvr.openRecord("once", "", detail.gameId)
                }
                ActionKey {
                    text: "Feature game"
                    px: 21
                    fill: detail.canListen ? "transparent" : app.mint
                    ink: detail.canListen ? "white" : "#10263c"
                    framed: true
                    onClicked: app.chooseGame(detail.gameId)
                }
            }
            Column {
                objectName: "radioEvidence"
                readonly property string text: detail.report.summary
                visible: !!detail.game.id && text.length > 0
                width: parent.width
                spacing: 12
                Flow {
                    id: stations
                    width: parent.width
                    spacing: 18
                    Repeater {
                        model: detail.report.feeds
                        Column {
                            id: broadcast
                            required property var modelData
                            width: detail.report.feeds.length === 2 ? (stations.width - stations.spacing) / 2 : stations.width
                            spacing: 5
                            LabelText {
                                width: parent.width
                                text: parent.modelData.caption
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                px: 19
                            }
                            LabelText {
                                width: parent.width
                                text: parent.modelData.note
                                visible: text.length > 0
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                px: 18
                                color: "#c4d5e2"
                            }
                            BroadcastFeedback {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: expanded ? parent.width : Math.min(parent.width, children[0].implicitWidth)
                                gameId: detail.gameId
                                expanded: detail.feedbackStation === feed.station
                                onEdit: station => detail.feedbackStation = station
                                feed: broadcast.modelData
                            }
                        }
                    }
                }
                LabelText {
                    width: parent.width
                    text: detail.report.missing
                    visible: text.length > 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    px: 18
                    color: "#c4d5e2"
                }
            }
            Loader {
                width: parent.width
                active: !detail.protectedScore
                sourceComponent: Column {
                    spacing: 18
                    readonly property var lines: detail.game.lines
                    readonly property var stats: detail.game.stats
                    readonly property var situation: detail.game.situation
                    readonly property var odds: detail.showOdds ? detail.game.odds : null
                    Rectangle {
                        visible: !!(parent.lines || parent.stats || parent.situation || detail.showOdds
                            || detail.links.length || detail.records || detail.recent.some(Boolean)
                            || detail.game.goals?.goals?.length || detail.game.leaders?.length)
                        width: parent.width
                        height: 1
                        color: app.divider
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: detail.links.length > 0
                        spacing: 20
                        Repeater {
                            model: detail.links
                            ActionKey {
                                required property var modelData
                                objectName: "detailLink-" + modelData.key
                                text: modelData.label + "  ↗"
                                hint: qsTr("Open %1 in your browser").arg(modelData.url)
                                ink: app.mint
                                px: 20
                                onClicked: {
                                    if (!detail.protectedScore && Details.providerUrl(modelData.url)
                                            && !Qt.openUrlExternally(modelData.url))
                                        app.notify(qsTr("Could not open the browser."))
                                }
                            }
                        }
                    }
                    LabelText {
                        objectName: "detailSeasonRecords"
                        visible: !!detail.records
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        px: 21
                        text: detail.records ? [detail.code("away") + "  " + detail.records.away,
                            qsTr("Season record"), detail.code("home") + "  " + detail.records.home].join("     ·     ") : ""
                        Accessible.description: detail.records?.updatedAt ? qsTr("Standings updated %1")
                            .arg(Qt.formatDateTime(new Date(detail.records.updatedAt), "MMM d h:mm AP")) : ""
                    }
                    LabelText {
                        objectName: "detailRecentForm"
                        visible: detail.recent.some(Boolean)
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        px: 21
                        wrapMode: Text.Wrap
                        text: visible ? qsTr("Last five, newest first") + "     ·     " +
                            detail.recent.map((results, index) => results ?
                                detail.code(index ? "home" : "away") + "   " + results.join("  ") : "")
                                .filter(Boolean).join("     ·     ") : ""
                    }
                    LabelText {
                        objectName: "oddsLine"
                        visible: detail.showOdds
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        px: 21
                        text: parent.odds ? [parent.odds.provider, parent.odds.details,
                            parent.odds.overUnder != null ? "O/U " + parent.odds.overUnder : ""].filter(Boolean).join("   ·   ") : "Odds unavailable"
                    }
                    LabelText {
                        visible: !!parent.situation
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: {
                            const s = parent.situation;
                            if (!s)
                                return "";
                            const bases = [s.onFirst && "1st", s.onSecond && "2nd", s.onThird && "3rd"].filter(Boolean);
                            return s.balls + " balls   ·   " + s.strikes + " strikes   ·   " + s.outs + " outs   ·   "
                                + (bases.length ? "On " + bases.join(", ") : "Bases empty") + (s.lastPlay ? "\n" + s.lastPlay : "");
                        }
                        px: 21
                    }
                    Rectangle {
                        id: innings
                        objectName: "lineScore"
                        readonly property var lines: parent.lines
                        visible: !!lines
                        width: parent.width
                        height: 132
                        radius: 14
                        color: "#17ffffff"
                        Column {
                            anchors.centerIn: parent
                            Repeater {
                                model: innings.lines ? ["", "away", "home"] : []
                                Row {
                                    id: line
                                    required property string modelData
                                    LabelText {
                                        width: 120
                                        height: 40
                                        text: line.modelData ? detail.code(line.modelData) :
                                            ({"MLB":"Inning", "NBA":"Quarter", "NFL":"Quarter", "COLLEGE-FOOTBALL":"Quarter",
                                                "MENS-COLLEGE-BASKETBALL":"Half"})[detail.game.league] || "Period"
                                        color: line.modelData ? "white" : app.mint
                                        px: 21
                                        bold: true
                                    }
                                    Repeater {
                                        model: innings.lines?.away ?? []
                                        LabelText {
                                            required property var modelData
                                            width: (innings.width - 160) / Math.max(1, innings.lines?.away.length ?? 0)
                                            height: 40
                                            text: line.modelData ? innings.lines?.[line.modelData]?.find(e => e.period === modelData.period)?.value ?? "–" : modelData.period
                                            horizontalAlignment: Text.AlignHCenter
                                            color: line.modelData ? "white" : app.mint
                                            px: 21
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Repeater {
                        model: parent.stats?.away ?? []
                        Row {
                            id: stat
                            required property var modelData
                            required property int index
                            width: parent.width
                            Repeater {
                                model: [stat.modelData.value, stat.modelData.label, detail.game.stats?.home[stat.index]?.value ?? "–"]
                                LabelText {
                                    required property var modelData
                                    required property int index
                                    objectName: "stat-" + stat.modelData.key + "-" + index
                                    width: parent.width / 3
                                    text: modelData
                                    horizontalAlignment: Text.AlignHCenter
                                    color: index === 1 ? "#bdcee3" : "white"
                                    px: 21
                                }
                            }
                        }
                    }
                    Repeater {
                        model: (detail.game.goals?.goals ?? []).concat(detail.game.leaders ?? [])
                        LabelText {
                            required property var modelData
                            width: parent.width
                            wrapMode: Text.Wrap
                            px: 21
                            text: detail.code(modelData.side) + "   ·   " + (modelData.scorer ?
                                [modelData.periodLabel, modelData.time, modelData.scorer].join("   ") :
                                modelData.name + "   ·   " + modelData.value + " " + modelData.key)
                        }
                    }
                    LabelText {
                        visible: !!detail.game.goals?.shootoutWinner
                        text: "Shootout winner   ·   " + detail.code(detail.game.goals?.shootoutWinner)
                        px: 21
                    }
                }
            }
        }
    }
}
