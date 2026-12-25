import QtQuick

// One palette per window. Keep accent-derived colors live when the desktop
// palette changes, without allocating a theme object in every delegate.
QtObject {
    readonly property color text: "#f8fbff"
    readonly property color muted: app.highContrast ? text : "#d3e1ed"
    readonly property color subtle: app.highContrast ? muted : "#b6c9da"
    readonly property color ink: "#10263c"
    readonly property color surface: app.highContrast ? "#fa102338" : "#9213263d"
    readonly property color selected: app.accentFill(app.highContrast ? 68 : 43)
    readonly property color stroke: app.highContrast ? "#ccffffff" : "#63d9eaff"
    readonly property color divider: app.highContrast ? "#72ffffff" : "#36dbeaff"
    readonly property color focus: app.mint
    readonly property color dialog: app.highContrast ? "#0c1e32" : "#fc11263d"
    readonly property color shade: app.highContrast ? "#d4061020" : "#a6071223"

    readonly property int caption: 16
    readonly property int body: 18
    readonly property int action: 20
    readonly property int section: 24
    readonly property int title: 30
    readonly property int display: 38

    readonly property int gap: 8
    readonly property int inset: 12
    readonly property int padding: 20
    readonly property int controlRadius: 12
    readonly property int panelRadius: 20
    readonly property int dialogRadius: 24
    readonly property int hoverMs: app.motion ? 100 : 0
}
