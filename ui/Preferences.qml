import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: picker
    color: app.dialogShade
    readonly property var dataSource: app.session.catalog
    property string league: "nhl"
    property bool favoritesOnly: false
    property bool leagueOrder: false
    readonly property var teamIds: {
        const query = search.text.trim().toLowerCase();
        const source = favoritesOnly ? dataSource.favoriteTeams : Object.keys(dataSource.teams);
        return source.filter(id => {
            const team = dataSource.teams[id];
            return team && (favoritesOnly || team.league === league) && (team.name + " " + team.code).toLowerCase().includes(query);
        });
    }
    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    Rectangle {
        anchors.centerIn: parent
        width: 1180
        height: Math.min(parent.height - 60, 880)
        color: app.dialogSurface
        border.color: "#65ffffff"
        radius: 24
        MouseArea {
            anchors.fill: parent
        }
        LabelText {
            x: 30
            height: 76
            px: 31
            bold: true
            text: "Manage Following"
        }
        ActionKey {
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 14
            framed: true
            glyph: "close"
            objectName: "closeFollowing"
            hint: "Dismiss"
            onClicked: app.overlay = ""
        }
        Rectangle {
            x: 30
            y: 75
            width: parent.width - x * 2
            height: 1
            color: app.divider
        }
        LabelText {
            x: 30
            y: 90
            px: 20
            color: "#d1dfec"
            text: picker.leagueOrder ? "Order followed leagues below favorites and watched games."
                 : "Enable scores for each league, then follow all games or pick teams."
        }
        Column {
            x: 30
            y: 137
            spacing: 8
            Repeater {
                model: !picker.leagueOrder ? picker.dataSource.leagues
                    : picker.dataSource.followedLeagues.map(id => picker.dataSource.leagues.find(row => row.id === id))
                Rectangle {
                    id: leagueRow
                    required property var modelData
                    required property int index
                    readonly property string code: modelData.id
                    readonly property bool included: picker.dataSource.enabledLeagues.includes(code)
                    readonly property bool following: picker.dataSource.followedLeagues.includes(code)
                    readonly property bool selected: !picker.favoritesOnly && picker.league === code
                    width: 558
                    height: 72
                    radius: 13
                    color: selected ? "#247df4d2" : "#13ffffff"
                    border.color: selected ? app.mint : "transparent"
                    Row {
                        visible: picker.leagueOrder
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Repeater {
                            model: [-1, 1]
                            ActionKey {
                                required property int modelData
                                objectName: (modelData < 0 ? "leagueUp-" : "leagueDown-") + leagueRow.code
                                enabled: leagueRow.index + modelData >= 0
                                    && leagueRow.index + modelData < picker.dataSource.followedLeagues.length
                                opacity: enabled ? 1 : 0.35
                                glyph: "down"
                                rotation: modelData < 0 ? 180 : 0
                                framed: true
                                hint: modelData < 0 ? "Move league up" : "Move league down"
                                onClicked: picker.dataSource.reorder(leagueRow.code, modelData, true)
                            }
                        }
                    }
                    ActionKey {
                        objectName: "teams-" + leagueRow.code
                        width: 260
                        height: parent.height
                        hint: "Pick teams in " + leagueRow.modelData.displayName
                        onClicked: {
                            search.clear();
                            picker.favoritesOnly = false;
                            picker.league = leagueRow.code;
                            teams.positionViewAtBeginning();
                        }
                        LabelText {
                            x: 16
                            width: parent.width - 20
                            height: parent.height
                            text: leagueRow.modelData.displayName
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 18
                            bold: true
                            px: 22
                        }
                    }
                    ActionKey {
                        visible: !picker.leagueOrder
                        x: 262
                        width: 124
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "enable-" + leagueRow.code
                        text: leagueRow.included ? "Enabled" : "Disabled"
                        px: 20
                        ink: leagueRow.included ? app.mint : "#aec1d6"
                        hint: "Toggle " + leagueRow.modelData.displayName + " scores"
                        onClicked: picker.dataSource.setEnabled(leagueRow.code)
                    }
                    ActionKey {
                        visible: !picker.leagueOrder
                        x: 387
                        width: 164
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: leagueRow.included
                        opacity: enabled ? 1 : 0.5
                        objectName: "follow-" + leagueRow.code
                        text: leagueRow.following ? "Following" : "Follow all"
                        ink: leagueRow.following ? app.mint : "white"
                        glyph: leagueRow.following ? "heart" : "outline"
                        px: 20
                        hint: "Follow all " + leagueRow.modelData.displayName + " games"
                        onClicked: picker.dataSource.followLeague(leagueRow.code)
                    }
                }
            }
        }
        ActionKey {
            objectName: "leagueOrder"
            x: 320
            y: 785
            visible: picker.dataSource.followedLeagues.length > 1
            framed: true
            text: picker.leagueOrder ? "Done ordering" : "Order leagues"
            ink: picker.leagueOrder ? app.mint : "white"
            onClicked: picker.leagueOrder = !picker.leagueOrder
        }
        ActionKey {
            objectName: "teams-2"
            x: 30
            y: 785
            framed: true
            text: "Favorites  ·  " + picker.dataSource.favoriteTeams.length
            ink: picker.favoritesOnly ? app.mint : "white"
            onClicked: {
                search.clear();
                picker.favoritesOnly = true;
                teams.positionViewAtBeginning();
            }
        }
        LabelText {
            x: 620
            y: 137
            height: 51
            px: 22
            bold: true
            text: picker.favoritesOnly ? "Favorites" : picker.dataSource.leagueName(picker.league)
        }
        TextField {
            id: search
            objectName: "searchTeams"
            x: 780
            y: 137
            width: 365
            height: 51
            leftPadding: 18
            placeholderText: "Find a team"
            font.family: app.typeface
            font.pixelSize: 21
            color: "white"
            placeholderTextColor: "#b9c7d5"
            background: Rectangle {
                color: "#33ffffff"
                radius: 12
                border.color: search.activeFocus ? app.mint : "#40ffffff"
            }
        }
        LabelText {
            anchors.centerIn: teams
            visible: !teams.count
            text: search.text ? "No matching teams" : "Use the hearts to add favorites."
            color: "#b9c7d5"
        }
        ListView {
            id: teams
            x: 610
            y: 208
            width: parent.width - x - 20
            height: parent.height - y - 75
            model: picker.teamIds
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: Item {
                id: teamRow
                required property string modelData
                required property int index
                readonly property var team: picker.dataSource.teams[modelData]
                readonly property bool favorite: picker.dataSource.favoriteTeams.includes(modelData)
                width: teams.width - 15
                height: 70
                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#40ffffff"
                }
                ActionKey {
                    objectName: "favorite-" + teamRow.modelData
                    hint: "Toggle favorite for " + (teamRow.team?.name || "")
                    height: parent.height
                    width: parent.width - (picker.favoritesOnly ? 124 : 122)
                    onClicked: picker.dataSource.favorite(teamRow.modelData)
                    TeamMark {
                        x: 12
                        y: 10
                        width: 50
                        height: 50
                        teamId: teamRow.modelData
                    }
                    LabelText {
                        x: 78
                        height: parent.height
                        width: parent.width - x - 65
                        px: 23
                        text: teamRow.team?.name || ""
                    }
                    Glyph {
                        x: parent.width - 48
                        y: 21
                        height: 28
                        width: 28
                        name: teamRow.favorite ? "heart" : "outline"
                        ink: teamRow.favorite ? app.mint : "#b9c7d5"
                    }
                }
                ActionKey {
                    visible: !picker.favoritesOnly
                    objectName: "schedule-" + teamRow.modelData
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Schedule"
                    px: 19
                    enabled: picker.dataSource.enabledLeagues.includes(picker.league)
                    opacity: enabled ? 1 : 0.4
                    onClicked: {
                        app.previewId = teamRow.modelData;
                        app.overlay = "Schedule";
                    }
                }
                Row {
                    visible: picker.favoritesOnly
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Repeater {
                        model: [-1, 1]
                        ActionKey {
                            required property int modelData
                            objectName: (modelData < 0 ? "up-" : "down-") + teamRow.modelData
                            enabled: !search.text && teamRow.index + modelData >= 0 && teamRow.index + modelData < teams.count
                            opacity: enabled ? 1 : 0.35
                            glyph: "down"
                            rotation: modelData < 0 ? 180 : 0
                            hint: modelData < 0 ? "Move up" : "Move down"
                            onClicked: picker.dataSource.reorder(teamRow.modelData, modelData)
                        }
                    }
                }
            }
        }
        LabelText {
            x: 620
            y: parent.height - 58
            text: picker.favoritesOnly ? "Use the arrows to set team priority." : picker.dataSource.enabledLeagues.includes(picker.league) ? picker.dataSource.status(picker.league) : "Enable this league to see scores and schedules."
            px: 20
            color: "#bdcfe2"
        }
    }
}
