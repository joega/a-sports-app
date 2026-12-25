import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: picker
    color: app.dialogShade
    readonly property var dataSource: app.session.catalog
    property string league: "nhl"
    property bool favoritesOnly: false
    Component.onCompleted: {
        if (app.orderFavoritesOnOpen) {
            favoritesOnly = true;
            app.orderFavoritesOnOpen = false;
        }
    }
    property bool leagueOrder: false
    // Some college teams are known only while their scoreboard is loaded.
    function teamName(id) {
        const [leagueId, number] = id.split(":");
        return dataSource.teams[id]?.name || (number ? dataSource.leagueName(leagueId) + " · Team " + number : id);
    }
    readonly property var teamIds: {
        const query = search.text.trim().toLowerCase();
        const source = favoritesOnly ? dataSource.favoriteTeams : Object.keys(dataSource.teams);
        return source.filter(id => {
            const team = dataSource.teams[id];
            return (favoritesOnly || team?.league === league)
                && [teamName(id), team?.code, id].join(" ").toLowerCase().includes(query);
        });
    }
    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    Rectangle {
        anchors.centerIn: parent
        id: panel
        width: Math.min(parent.width - 28, 1180)
        height: Math.min(parent.height - 28, 880)
        readonly property real leagueWidth: Math.round((width - 72) * 0.49)
        readonly property real rightX: leagueWidth + 48
        readonly property real rowHeight: Math.floor((height - 224) / 8) - 6
        color: app.dialogSurface
        border.width: 1.25
        border.pixelAligned: false
        antialiasing: true
        border.color: app.design.stroke
        radius: app.design.dialogRadius
        MouseArea {
            anchors.fill: parent
        }
        ActionKey {
            id: back
            visible: app.fromSettings
            objectName: "panelBack"
            hint: "Back to Settings"
            x: 14
            y: 14
            width: 48
            glyph: "left"
            iconSize: 24
            onClicked: app.backFromPanel()
        }
        LabelText {
            x: back.visible ? 70 : 32
            height: 76
            px: app.design.title
            bold: true
            text: "Manage Following"
        }
        ActionKey {
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 14
            width: height
            framed: true
            iconSize: 22
            glyph: "close"
            objectName: "closeFollowing"
            hint: "Dismiss"
            onClicked: app.overlay = ""
        }
        Rectangle {
            x: 32
            y: 75
            width: parent.width - x * 2
            height: 1.25
            color: app.divider
        }
        Row {
            x: 24
            y: 88
            Repeater {
                model: picker.leagueOrder ? ["League priority"] : panel.leagueWidth < 506
                    ? ["League", "Show in\nScores", "Follow every\ngame"]
                    : ["League", "Show in Scores", "Follow every game"]
                LabelText {
                    required property string modelData
                    required property int index
                    width: panel.leagueWidth * (index === 0 ? 0.39 : index === 1 ? 0.28 : 0.33)
                    height: 46
                    px: 18
                    leftPadding: index === 0 ? 12 : 0
                    horizontalAlignment: index === 0 ? Text.AlignLeft : Text.AlignHCenter
                    color: "#c4d5e2"
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    text: modelData
                }
            }
        }
        Column {
            x: 24
            y: 143
            spacing: 6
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
                    width: panel.leagueWidth
                    height: panel.rowHeight
                    radius: 13
                    color: selected ? app.accentFill(0x24) : "#13ffffff"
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
                        width: parent.width * 0.39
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
                            text: leagueRow.code === "mens-college-basketball" ? "NCAAM" : leagueRow.modelData.displayName
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 18
                            bold: true
                            px: 22
                        }
                    }
                    ActionKey {
                        visible: !picker.leagueOrder
                        x: parent.width * 0.39
                        width: parent.width * 0.28
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "enable-" + leagueRow.code
                        text: leagueRow.included ? "On" : "Off"
                        px: 20
                        ink: leagueRow.included ? app.mint : "#aec1d6"
                        hint: "Toggle " + leagueRow.modelData.displayName + " scores"
                        onClicked: picker.dataSource.setEnabled(leagueRow.code)
                    }
                    ActionKey {
                        visible: !picker.leagueOrder
                        x: parent.width * 0.67
                        width: parent.width * 0.33
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: leagueRow.included
                        opacity: enabled ? 1 : 0.5
                        objectName: "follow-" + leagueRow.code
                        text: leagueRow.following ? "On" : "Off"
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
            x: 24 + panel.leagueWidth - width
            y: panel.height - 66
            px: 19
            visible: picker.dataSource.followedLeagues.length > 1
            framed: true
            text: picker.leagueOrder ? "Done ordering" : "Order leagues"
            ink: picker.leagueOrder ? app.mint : "white"
            onClicked: picker.leagueOrder = !picker.leagueOrder
        }
        ActionKey {
            objectName: "teams-2"
            x: 24
            y: panel.height - 66
            px: 19
            framed: true
            text: "Order favorites  ·  " + picker.dataSource.favoriteTeams.length
            ink: picker.favoritesOnly ? app.mint : "white"
            onClicked: {
                search.clear();
                picker.favoritesOnly = true;
                teams.positionViewAtBeginning();
            }
        }
        LabelText {
            x: panel.rightX
            width: search.x - x - 8
            y: 84
            height: 51
            px: 22
            bold: true
            text: picker.favoritesOnly ? "Favorites" : picker.dataSource.leagueName(picker.league)
        }
        TextField {
            id: search
            objectName: "searchTeams"
            x: panel.rightX + 165
            y: 84
            width: parent.width - x - 24
            height: 51
            leftPadding: 44
            placeholderText: "Find a team"
            Accessible.name: placeholderText
            selectByMouse: true
            Glyph {
                x: 13
                width: 22
                height: width
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                ink: app.design.muted
            }
            font.family: app.typeface
            font.pixelSize: 21
            color: "white"
            placeholderTextColor: "#b9c7d5"
            background: Rectangle {
                color: "#32172232"
                radius: app.design.controlRadius
                border.width: search.activeFocus ? 2 : 1
                border.color: search.activeFocus ? app.mint : app.design.stroke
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
            function moveFavorite(teamId, step) {
                // Reordering rebuilds delegates. Follow the same team even
                // when the active filter hides its new neighbor.
                picker.dataSource.reorder(teamId, step);
                currentIndex = picker.teamIds.indexOf(teamId);
                forceLayout();
                positionViewAtIndex(currentIndex, ListView.Contain);
                currentItem?.focusFavorite();
            }
            x: panel.rightX
            y: 143
            width: parent.width - x - 14
            height: 8 * (panel.rowHeight + 6) - 6
            readonly property real rowHeight: height / (panel.height < 780 ? 7 : 9)
            snapMode: ListView.SnapToItem
            model: picker.teamIds
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: teams.contentHeight > teams.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }
            delegate: Item {
                id: teamRow
                required property string modelData
                required property int index
                readonly property string displayName: picker.teamName(modelData)
                readonly property bool favorite: picker.dataSource.favoriteTeams.includes(modelData)
                width: teams.width - 15
                height: teams.rowHeight
                function focusFavorite() { favoriteButton.forceActiveFocus(Qt.ShortcutFocusReason); }
                Keys.onPressed: event => {
                    if (event.modifiers !== Qt.ControlModifier || !teamRow.favorite
                            || (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down))
                        return;
                    event.accepted = true;
                    teams.moveFavorite(teamRow.modelData, event.key === Qt.Key_Up ? -1 : 1);
                }
                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#40ffffff"
                }
                ActionKey {
                    id: favoriteButton
                    objectName: "favorite-" + teamRow.modelData
                    hint: "Toggle favorite for " + teamRow.displayName
                    height: parent.height
                    width: parent.width - (picker.favoritesOnly ? 173 : 120)
                    onClicked: picker.dataSource.favorite(teamRow.modelData)
                    TeamMark {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(50, parent.height - 12)
                        height: 50
                        teamId: teamRow.modelData
                    }
                    LabelText {
                        x: 64
                        height: parent.height
                        width: parent.width - x - 48 - app.design.gap
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 18
                        px: 22
                        text: teamRow.displayName
                    }
                    Glyph {
                        x: parent.width - 42
                        anchors.verticalCenter: parent.verticalCenter
                        height: 28
                        width: 28
                        name: teamRow.favorite ? "heart" : "outline"
                        ink: teamRow.favorite ? app.mint : "#b9c7d5"
                    }
                }
                ActionKey {
                    objectName: "schedule-" + teamRow.modelData
                    anchors.right: parent.right
                    anchors.rightMargin: picker.favoritesOnly ? 108 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: picker.favoritesOnly ? "" : qsTr("Team page")
                    glyph: picker.favoritesOnly ? "right" : ""
                    hint: qsTr("Open %1 team page").arg(teamRow.displayName)
                    ink: app.mint
                    px: 19
                    enabled: picker.dataSource.enabledLeagues.includes(teamRow.modelData.split(":")[0])
                    opacity: enabled ? 1 : 0.4
                    onClicked: app.openTeam(teamRow.modelData)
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
            x: panel.rightX
            width: parent.width - x - 24
            y: parent.height - 54
            text: picker.favoritesOnly ? qsTr("Move favorites with Ctrl+↑ or Ctrl+↓.") : picker.dataSource.enabledLeagues.includes(picker.league) ? picker.dataSource.status(picker.league) : "Enable this league to see scores and schedules."
            px: 20
            color: "#bdcfe2"
        }
    }
}
