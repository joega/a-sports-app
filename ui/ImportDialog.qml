import QtQuick
import QtQuick.Controls

SportsDialog {
    id: dialog
    objectName: "importDialog"
    title: "Import from Sportray and Yakker"
    panelWidth: 1110
    panelHeight: confirmation ? Math.min(900, 390 + details.length * 36) : 900
    readonly property var migration: app.migration
    readonly property var report: migration.report
    readonly property var details: (report.conflicts || []).concat(report.warnings || [])
    readonly property bool staged: report.staged === true
    readonly property bool working: app.dvr.working || app.dvr.managed || app.session.player.canStop
    readonly property string sports: migration.sports || "desktop"
    readonly property string radio: migration.radio || "desktop"
    readonly property string activeName: report.active ? "Imported " + report.active.slice(0, 8) : "Original"
    property string confirmation: ""
    property bool expanded: false
    onDetailsChanged: expanded = false
    property string confirmationToken: ""

    function preview(sportChoice, radioChoice) {
        if (!migration.busy)
            migration.run("preview", sportChoice, radioChoice, "");
    }
    function confirm(action) {
        confirmationToken = report.token || "";
        confirmation = action;
        cancel.forceActiveFocus(Qt.TabFocusReason);
    }
    function count(value, label) {
        return (value ?? 0) + " " + label + (value === 1 ? "" : "s");
    }
    function bytes(value) {
        if (!Number.isFinite(value) || value < 0)
            return "unknown";
        const units = ["B", "KiB", "MiB", "GiB", "TiB"];
        let i = 0;
        while (value >= 1024 && i < units.length - 1) {
            value /= 1024;
            i++;
        }
        return value.toFixed(i ? 1 : 0) + " " + units[i];
    }
    Component.onCompleted: {
        if (!staged && !migration.busy)
            preview(sports, radio);
    }

    component Note: LabelText {
        width: parent.width
        px: 19
        color: "#c4d5e2"
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
    component ButtonKey: ActionKey {
        px: 20
        framed: true
        opacity: enabled ? 1 : 0.45
    }
    component Winner: Row {
        id: choice
        required property string kind
        readonly property bool sport: kind === "sports"
        spacing: 10
        LabelText {
            width: 178
            height: 44
            text: choice.sport ? "Sportray" : "Yakker"
            px: 21
            bold: true
        }
        Repeater {
            model: ["desktop", "widget", "current"]
            ButtonKey {
                required property string modelData
                readonly property bool selected: (choice.sport ? dialog.sports : dialog.radio) === modelData
                objectName: "import-" + choice.kind + "-" + modelData
                text: modelData === "desktop" ? "Desktop" : modelData === "widget" ? "Widget" : "This app"
                hint: (choice.sport ? "Sportray" : "Yakker") + " priority · " + text + (selected ? " · Selected" : "")
                width: 171
                height: 44
                ink: selected ? app.mint : "white"
                fill: selected ? app.accentFill(0x32, "#323fcfbd") : "transparent"
                enabled: !dialog.migration.busy && !dialog.staged && !dialog.confirmation
                onClicked: dialog.preview(choice.sport ? modelData : dialog.sports,
                                          choice.sport ? dialog.radio : modelData)
            }
        }
    }

    Flickable {
        id: review
        width: parent.width
        visible: !dialog.confirmation && !dialog.expanded
        height: Math.min(inventory.height, Math.max(0, footer.y - 14 - (dialog.details.length ? 140 : 0)))
        contentWidth: width
        contentHeight: inventory.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: review.contentHeight > review.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        Column {
            id: inventory
            width: parent.width - 20
            spacing: 12
            LabelText {
                width: parent.width
                px: 21
                color: app.mint
                bold: true
                text: "Active profile  ·  " + dialog.activeName
                    + (dialog.report.teams !== undefined ? "     /     Merged copy  ·  "
                       + dialog.count(dialog.report.teams, "team") + "  ·  " + dialog.count(dialog.report.recordings, "recording") : "")
            }
            Column {
                width: parent.width
                spacing: 4
                Repeater {
                    model: [null].concat(dialog.report.sources || [])
                    Rectangle {
                        id: source
                        required property var modelData
                        readonly property bool header: !modelData
                        readonly property bool missing: !header && !modelData.present
                        objectName: header ? "importHeadings" : "importSource-" + modelData.id
                        width: parent.width
                        height: header ? 34 : 44
                        radius: 8
                        color: header ? "transparent" : "#10ffffff"
                        LabelText {
                            x: 12
                            height: parent.height
                            width: 253
                            px: 18
                            bold: true
                            text: source.header ? "Source" : source.modelData.name
                        }
                        LabelText {
                            x: 277
                            height: parent.height
                            px: 18
                            color: "#c4d5e2"
                            visible: source.missing
                            text: "Not found"
                        }
                        Row {
                            x: 265
                            height: parent.height
                            visible: !source.missing
                            Repeater {
                                model: ["teams", "stations", "favorites", "watches", "recordings", "clips", "schedules"]
                                LabelText {
                                    required property string modelData
                                    width: (source.width - 265) / 7
                                    height: parent.height
                                    horizontalAlignment: Text.AlignHCenter
                                    px: source.header ? 17 : 19
                                    color: source.header ? "#c4d5e2" : "white"
                                    text: source.header ? modelData[0].toUpperCase() + modelData.slice(1)
                                                       : String(source.modelData[modelData] ?? 0)
                                }
                            }
                        }
                    }
                }
            }
            Note {
                visible: !!dialog.report.sources
                text: dialog.count(dialog.report.duplicates, "duplicate") + "  ·  "
                      + dialog.count(dialog.report.unavailable, "unavailable file") + "  ·  "
                      + dialog.bytes(dialog.report.requiredBytes) + " needed  ·  "
                      + dialog.bytes(dialog.report.freeBytes) + " free"
            }
            Rectangle { width: parent.width; height: 1; color: "#50ffffff" }
            Note {
                color: "white"
                text: dialog.staged ? "These choices were used for the separate copy."
                     : dialog.report.reusable ? "A copy already exists for these choices. Verify it or change which source takes priority."
                     : "Choose which settings and conflicting IDs to keep. Other sources still add unique favorites."
            }
            Winner { kind: "sports" }
            Winner { kind: "radio" }
        }
    }

    LabelText {
        id: detailHeading
        y: review.visible ? review.height + 6 : 0
        height: 44
        visible: dialog.details.length > 0
        width: parent.width
        text: "Review   ·   " + dialog.count(dialog.report.conflicts?.length, "conflict")
            + "   ·   " + dialog.count(dialog.report.warnings?.length, "warning")
        color: "#ffccaa"
        bold: true
        px: 20
    }
    ActionKey {
        objectName: "importExpand"
        visible: !dialog.confirmation && (dialog.expanded || items.contentHeight > items.height)
        anchors.right: parent.right
        y: detailHeading.y
        height: detailHeading.height
        ink: app.mint
        px: 19
        text: dialog.expanded ? "‹  Back to sources" : "Review all  ›"
        onClicked: {
            dialog.expanded = !dialog.expanded;
            items.positionViewAtBeginning();
        }
    }
    ListView {
        id: items
        objectName: "importDetails"
        y: detailHeading.y + detailHeading.height
        width: parent.width
        height: Math.max(0, footer.y - y - 10)
        visible: count > 0
        model: dialog.details
        clip: true
        activeFocusOnTab: true
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: items.contentHeight > items.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }
        delegate: Note {
            required property int index
            required property string modelData
            width: items.width - 24
            bottomPadding: 7
            text: (index + 1) + ".  " + modelData
        }
    }

    Column {
        id: footer
        width: parent.width
        anchors.bottom: parent.bottom
        spacing: 10
        Rectangle { width: parent.width; height: 1; color: "#50ffffff" }
        Note {
            visible: !!text
            objectName: "importProblem"
            color: "#ffccaa"
            maximumLineCount: 3
            elide: Text.ElideRight
            text: app.dvr.managed ? "Turn off the login recorder in Library before switching profiles."
                : dialog.migration.error || (dialog.working && (dialog.staged || dialog.report.canRollback)
                ? "Stop playback and finish recording before switching profiles." : "")
        }
        Note {
            visible: !!dialog.confirmation
            objectName: "importDestination"
            text: "Active profile   ·   " + dialog.activeName + "     →     "
                + (dialog.confirmation === "rollback" ? "Previous profile" : "Imported copy " + dialog.confirmationToken.slice(0, 8))
            bold: true
            color: "white"
        }
        Note {
            objectName: "importStatus"
            color: dialog.staged || dialog.confirmation ? app.mint : "#c4d5e2"
            text: dialog.migration.busy ? "Checking or copying files. You can dismiss this dialog and return later."
                : dialog.confirmation === "rollback" ? "Restart with your previous profile? New captures stay with the imported profile."
                : dialog.confirmation === "activate" ? "Restart with the copied profile? Stop matching rules and alerts in the old apps before enabling them here."
                : dialog.staged ? "Copy ready. Your active profile stays unchanged until you switch. Alerts and imported schedules are paused."
                : "Review the sources before copying. Originals stay untouched. Alerts and imported schedules stay paused."
        }
        Row {
            spacing: 12
            visible: !dialog.confirmation
            ButtonKey {
                objectName: "importPreview"
                text: "Refresh preview"
                enabled: !dialog.migration.busy
                onClicked: dialog.preview(dialog.sports, dialog.radio)
            }
            ButtonKey {
                objectName: "importStage"
                text: dialog.report.reusable ? "Verify existing copy" : "Copy to new profile"
                visible: !dialog.staged
                enabled: !dialog.migration.busy && !!dialog.report.ready && !!dialog.report.token && !dialog.migration.error
                fill: app.mint
                ink: "#11243a"
                onClicked: dialog.migration.run("stage", dialog.sports, dialog.radio, dialog.report.token)
            }
            ButtonKey {
                objectName: "importActivate"
                visible: dialog.staged
                text: "Switch profile…"
                enabled: !dialog.migration.busy && !dialog.working && !!dialog.report.token
                fill: app.mint
                ink: "#11243a"
                onClicked: dialog.confirm("activate")
            }
            ButtonKey {
                objectName: "importRollback"
                visible: !!dialog.report.canRollback
                text: "Roll back…"
                enabled: !dialog.migration.busy && !dialog.working
                onClicked: dialog.confirm("rollback")
            }
        }
        Row {
            spacing: 12
            visible: !!dialog.confirmation
            ButtonKey {
                id: cancel
                objectName: "importCancel"
                text: "Cancel"
                onClicked: dialog.confirmation = ""
            }
            ButtonKey {
                objectName: "importConfirm"
                text: dialog.confirmation === "rollback" ? "Roll back and restart" : "Switch and restart"
                fill: app.mint
                ink: "#11243a"
                enabled: !dialog.migration.busy && !dialog.working
                    && dialog.confirmationToken === (dialog.report.token || "")
                    && (dialog.confirmation === "rollback" ? !!dialog.report.canRollback : dialog.staged)
                onClicked: {
                    app.switchImport(dialog.confirmation, dialog.confirmationToken);
                    dialog.confirmation = "";
                }
            }
        }
    }
}
