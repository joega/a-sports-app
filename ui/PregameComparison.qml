import QtQuick

// The two columns line up with the matchup above. A partial window is
// intentionally blank for that team, never filled from an older season.
Rectangle {
    id: comparison
    required property var records
    required property var recent
    required property var codes
    visible: !!records || recent.some(Boolean)
    height: body.height + 16
    radius: 14
    color: "#0dffffff"

    Column {
        id: body
        width: parent.width
        y: 8
        spacing: 4
        Item {
            objectName: "detailSeasonRecords"
            width: parent.width
            height: 36
            visible: !!comparison.records
            readonly property string text: visible ? [comparison.codes[0], comparison.records.away,
                qsTr("Season record"), comparison.codes[1], comparison.records.home].join("  ") : ""
            Accessible.role: Accessible.StaticText
            Accessible.name: text
            Accessible.description: comparison.records?.updatedAt ? qsTr("Standings updated %1")
                .arg(Qt.formatDateTime(new Date(comparison.records.updatedAt), "MMM d h:mm AP")) : ""
            LabelText {
                anchors.centerIn: parent
                text: qsTr("Season record")
                color: "#c5d6e7"
                px: 20
            }
            Repeater {
                model: ["away", "home"]
                LabelText {
                    required property string modelData
                    required property int index
                    width: parent.width * 0.35
                    x: index ? parent.width - width : 0
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: comparison.records?.[modelData] ?? ""
                    bold: true
                    px: 22
                }
            }
        }
        Item {
            objectName: "detailRecentForm"
            width: parent.width
            height: 40
            visible: comparison.recent.some(Boolean)
            readonly property string text: qsTr("Last five, newest first") + "  " +
                comparison.recent.map((results, index) => results ?
                    comparison.codes[index] + "  " + results.join("  ") : "").filter(Boolean).join("  ")
            Accessible.role: Accessible.StaticText
            Accessible.name: text
            LabelText {
                anchors.centerIn: parent
                text: qsTr("Last five, newest first")
                color: "#c5d6e7"
                px: 20
            }
            Repeater {
                model: comparison.recent
                Item {
                    id: form
                    required property var modelData
                    required property int index
                    width: parent.width * 0.35
                    x: index ? parent.width - width : 0
                    height: parent.height
                    LabelText {
                        anchors.centerIn: parent
                        visible: !form.modelData
                        text: "—"
                        color: "#bdcee3"
                        px: 20
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Repeater {
                            model: form.modelData ?? []
                            Rectangle {
                                id: result
                                required property string modelData
                                width: 36
                                height: 32
                                radius: 8
                                readonly property color ink: modelData === "W" ? app.mint : "#ffb6a7"
                                color: Qt.alpha(ink, 0.13)
                                LabelText {
                                    anchors.centerIn: parent
                                    color: result.ink
                                    text: result.modelData
                                    bold: true
                                    px: 19
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
