import QtQuick

SportsDialog {
    title: qsTr("Notification center")
    panelWidth: 860
    panelHeight: 680
    NotificationList { anchors.fill: parent }
}
