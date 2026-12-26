import QtQuick

// One palette per window. Keep accent-derived colors live when the desktop
// palette changes, without allocating a theme object in every delegate.
QtObject {
    readonly property color text: "#f8fbff"
    readonly property color muted: app.highContrast ? text : "#d3e1ed"
    readonly property color subtle: app.highContrast ? muted : "#b6c9da"
    readonly property color ink: "#10263c"
    readonly property color surface: app.highContrast ? "#fa102338" : "#9213263d"
    readonly property color field: app.highContrast ? "#08182a" : "#68102032"
    readonly property color selected: app.accentFill(app.highContrast ? 68 : 43)
    readonly property color selectedStroke: app.highContrast ? focus : Qt.alpha(focus, 0.46)
    readonly property color stroke: app.highContrast ? "#ccffffff" : "#63d9eaff"
    readonly property color divider: app.highContrast ? "#72ffffff" : "#36dbeaff"
    readonly property color focus: app.mint
    readonly property color dialog: app.highContrast ? "#0c1e32" : "#fc11263d"
    readonly property color shade: app.highContrast ? "#d4061020" : "#a6071223"

    // Limit the extra shade to the strip under labels over photography.
    readonly property color photoLabelShade: app.highContrast ? "#bd081324" : "#82081324"
    readonly property color photoActionShade: app.highContrast ? "#bd081324" : "#74081324"

    // Qt 6.5 predates font.features. Newer versions can keep scores and clocks
    // steady with tabular digits, including times embedded in action captions.
    readonly property var numberFeatures: Qt.font({ pixelSize: body }).features === undefined ? null : ({ tnum: 1 })

    // One set of QFonts per window. Replacing the family invalidates all
    // cached weights, including those already used by visible delegates.
    readonly property var labelFonts: ({family: app.typeface, styles: {}})

    // These are logical pixels. The stage applies the desktop scale once.
    readonly property int micro: 14
    readonly property int caption: 16
    readonly property int body: 18
    readonly property int action: 20
    readonly property int lead: 22
    readonly property int section: 24
    readonly property int title: 30
    readonly property int display: 38
    readonly property int headline: 46
    readonly property int featuredTime: 86
    readonly property int featuredScore: 126

    readonly property int gap: 8
    readonly property int inset: 12
    readonly property int padding: 20
    readonly property int controlHeight: 48
    readonly property int controlIcon: 24
    readonly property int controlRadius: 12
    readonly property int panelRadius: 20
    readonly property int dialogRadius: 24
    readonly property int hoverMs: app.motion && app.visible && app.visibility !== Window.Minimized ? 100 : 0
}
