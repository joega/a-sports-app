import QtQuick

// The window owns the buttons. The visible player supplies their layout
// and their place in the keyboard traversal order.
Item {
    required property int playSize
    required property int skipSize
    property int skipWidth: skipSize + 8
    property int stationSize: 36
    property bool stations: false
    property int spacing: 0
    implicitWidth: childrenRect.width
    implicitHeight: childrenRect.height
}
