import QtQuick

// A one-unit, aliased pen can round an entire edge away when the desktop
// fits a narrow tile. Keep the stroke inside the bounds at fractional scales.
Rectangle {
    property bool focused: false
    property bool outlined: true
    antialiasing: true
    radius: Math.min(app.design?.controlRadius ?? 12, height / 4)
    color: app.design?.field ?? "#68102032"
    border.pixelAligned: false
    border.width: focused ? 2.5 : outlined ? 1.5 : 0
    border.color: focused ? app.mint : app.design?.stroke ?? "#63d9eaff"
}
