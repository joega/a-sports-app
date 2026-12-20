import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: picker
    color: "#88061020"
    readonly property var dataSource: app.session.catalog
    property string league: "nhl"
    property bool favoritesOnly: false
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
        x: 30
        y: 82
        width: 770
        height: Math.min(parent.height - y - 24, 910)
        color: "#fa10263c"
        border.color: "#65ffffff"
        radius: 24
        MouseArea {
            anchors.fill: parent
        }
        LabelText {
            x: 30
            y: 24
            px: 32
            bold: true
            text: "Manage Following"
        }
        ActionKey {
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 18
            glyph: "close"
            objectName: "closeFollowing"
            hint: "Dismiss"
            onClicked: app.overlay = ""
        }
        LabelText {
            x: 30
            y: 79
            px: 20
            color: "#d1dfec"
            text: "Enable scores for each league, then follow all games or pick teams."
        }
        Row {
            x: 30
            y: 123
            spacing: 18
            Repeater {
                model: ["nhl", "mlb"]
                Rectangle {
                    id: leagueRow
                    required property string modelData
                    width: 346
                    height: 112
                    radius: 15
                    color: "#19ffffff"
                    readonly property bool included: picker.dataSource.enabledLeagues.includes(modelData)
                    readonly property bool following: picker.dataSource.followedLeagues.includes(modelData)
                    LabelText {
                        x: 16
                        y: 12
                        height: 40
                        bold: true
                        text: leagueRow.modelData.toUpperCase()
                    }
                    ActionKey {
                        x: parent.width - width - 14
                        y: 8
                        objectName: "enable-" + leagueRow.modelData
                        text: leagueRow.included ? "Enabled" : "Disabled"
                        ink: leagueRow.included ? app.mint : "#aec1d6"
                        hint: "Toggle " + leagueRow.modelData.toUpperCase() + " scores"
                        onClicked: picker.dataSource.setEnabled(leagueRow.modelData)
                    }
                    ActionKey {
                        x: 10
                        y: 53
                        enabled: leagueRow.included
                        opacity: enabled ? 1 : 0.5
                        objectName: "follow-" + leagueRow.modelData
                        text: leagueRow.following ? "Following all games" : "Follow all games"
                        ink: leagueRow.following ? app.mint : "white"
                        glyph: leagueRow.following ? "heart" : "outline"
                        px: 21
                        onClicked: picker.dataSource.followLeague(leagueRow.modelData)
                    }
                }
            }
        }
        Row {
            x: 26
            y: 258
            spacing: 12
            Repeater {
                model: ["NHL", "MLB", "Favorites"]
                ActionKey {
                    required property string modelData
                    required property int index
                    objectName: "teams-" + index
                    framed: true
                    text: modelData
                    ink: (picker.favoritesOnly ? index === 2 : modelData.toLowerCase() === picker.league) ? app.mint : "white"
                    onClicked: {
                        search.clear();
                        picker.favoritesOnly = index === 2;
                        if (!picker.favoritesOnly)
                            picker.league = modelData.toLowerCase();
                        teams.positionViewAtBeginning();
                    }
                }
            }
        }
        TextField {
            id: search
            objectName: "searchTeams"
            x: 430
            y: 256
            width: 310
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
            x: 25
            y: 322
            width: parent.width - 50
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
                    width: parent.width - (picker.favoritesOnly ? 124 : 0)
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
            x: 32
            y: parent.height - 52
            text: picker.favoritesOnly ? "Use the arrows to set team priority." : "Watch a single game from Scores without following a team."
            px: 20
            color: "#bdcfe2"
        }
    }
}
