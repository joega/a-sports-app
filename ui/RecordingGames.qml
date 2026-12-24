import QtQuick
import QtQuick.Controls.Basic

Row {
    id: bar
    required property var groups
    readonly property var catalog: app.session.catalog
    readonly property var byShow: {
        const result = new Map();
        if (app.dvr.masked || !app.dvr.matchups)
            return result;
        for (const [key, parts] of groups) {
            const ids = new Set(parts.map(p => p.gameId).filter(Boolean));
            if (ids.size !== 1)
                continue;
            const id = Array.from(ids)[0];
            const game = app.dvr.matchups[id];
            if (!game?.a || !game.b || !game.league)
                continue;
            const league = catalog.leagueName(game.league);
            const label = qsTr("%1 at %2").arg(code(game.a)).arg(code(game.b));
            const names = qsTr("%1 at %2").arg(name(game.a)).arg(name(game.b));
            const stamp = parts[0].plannedStart || parts[0].startedAt;
            const date = stamp ? Qt.formatDateTime(new Date(stamp), "MMM d, yyyy HH:mm") : "";
            result.set(key, {id, league:game.league, a:game.a, b:game.b, label,
                title:[label, date].filter(Boolean).join(" · "),
                search:[league, game.league, names, label, date].join(" ")});
        }
        return result;
    }
    function name(id) { return catalog.teams[id]?.name || id; }
    function code(id) { return catalog.teams[id]?.code || name(id); }
    property string league: ""
    property string team: ""
    property string game: ""
    readonly property bool filtered: !!league || !!team || !!game
    function reset() { league = ""; team = ""; game = ""; }
    function matchesTeam(row) { return !team || row.a === team || row.b === team; }
    function accepts(key) {
        if (!filtered)
            return true;
        const row = byShow.get(key);
        return !!row && (!league || league === row.league) && matchesTeam(row) && (!game || row.id === game);
    }
    readonly property var choices: {
        const leagues = new Map(), teams = new Map(), games = new Map();
        for (const row of byShow.values()) {
            leagues.set(row.league, catalog.leagueName(row.league));
            if (league && league !== row.league)
                continue;
            for (const id of [row.a, row.b])
                teams.set(id, name(id));
            if (matchesTeam(row) && !games.has(row.id))
                games.set(row.id, row.title);
        }
        const sorted = entries => Array.from(entries).sort((a, b) => a[1].localeCompare(b[1]));
        return {leagues:sorted(leagues), teams:sorted(teams), games:Array.from(games)};
    }
    // Deletions and spoiler protection can remove a selected game.
    onChoicesChanged: {
        if (league && !choices.leagues.some(item => item[0] === league))
            reset();
        if (team && !choices.teams.some(item => item[0] === team))
            team = "";
        if (game && !choices.games.some(item => item[0] === game))
            game = "";
    }
    visible: byShow.size > 0
    spacing: 7
    height: 38
    component Picker: ComboBox {
        id: picker
        required property string selected
        required property string caption
        required property var choices
        Accessible.name: caption
        model: [["", caption]].concat(choices)
        currentIndex: model.findIndex(item => item[0] === selected)
        height: bar.height
        indicator: Glyph {
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            ink: app.mint
            name: "down"
        }
        rightPadding: 28
        palette.buttonText: app.mint
        palette.window: app.dialogSurface
        palette.base: app.dialogSurface
        palette.highlight: "#305269"
        background: Rectangle {
            radius: 11
            color: "#240a1b30"
            border.color: picker.activeFocus ? app.mint : "#7fffffff"
        }
        contentItem: LabelText {
            text: picker.model[picker.currentIndex]?.[1] ?? picker.caption
            color: picker.selected ? app.mint : "white"
            px: 16
            leftPadding: 4
        }
        delegate: ItemDelegate {
            required property var modelData
            required property int index
            width: picker.popup.width - 2
            height: 40
            highlighted: picker.highlightedIndex === index
            contentItem: LabelText { text: modelData[1]; px: 17 }
        }
        popup.width: 330
        popup.x: width - popup.width
        onVisibleChanged: if (!visible) popup.close()
    }
    Picker {
        objectName: "recordingLeague"
        width: bar.width * 0.24
        caption: qsTr("All leagues")
        selected: bar.league
        choices: bar.choices.leagues
        onActivated: index => {
            bar.league = model[index][0];
            bar.team = "";
            bar.game = "";
        }
    }
    Picker {
        objectName: "recordingTeam"
        width: bar.width * 0.32
        caption: qsTr("All teams")
        selected: bar.team
        choices: bar.choices.teams
        onActivated: index => {
            bar.team = model[index][0];
            bar.game = "";
        }
    }
    Picker {
        objectName: "recordingMatchup"
        width: bar.width * 0.44 - bar.spacing * 2
        caption: qsTr("All matchups")
        selected: bar.game
        choices: bar.choices.games
        onActivated: index => bar.game = model[index][0]
    }
}
