import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: form
    panelWidth: 880
    panelHeight: 720
    title: "Diagnostics"
    property string report: ""
    property string feedback: ""
    property bool saved: false

    function refresh() {
        const dvr = app.dvr;
        report = app.desktopService.previewDiagnostics(!!dvr.service?.ready,
            dvr.service?.state ?? "", dvr.saved, dvr.state);
        feedback = "";
    }
    Component.onCompleted: refresh()

    Connections {
        target: app.desktopService
        function onPathChosen(purpose, path) {
            if (purpose === "diagnostics")
                destination.text = path;
        }
        function onPathError(reason) {
            form.saved = false;
            form.feedback = reason;
        }
    }

    Column {
        width: parent.width
        spacing: 16
        LabelText {
            width: parent.width
            px: 20
            wrapMode: Text.Wrap
            color: "#dce5f2"
            text: "Review the exact report below. It excludes logs, paths, stations, URLs, scores and audio. Nothing is sent automatically."
        }
        Rectangle {
            width: parent.width
            height: 294
            color: "#48122131"
            radius: 14
            ScrollView {
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: availableWidth
                clip: true
                TextArea {
                    objectName: "diagnosticsPreview"
                    Accessible.name: "Diagnostics report preview"
                    text: form.report
                    font.family: app.typeface
                    font.pixelSize: 20
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    color: "white"
                    background: null
                }
            }
        }
        Row {
            spacing: 12
            RecordField {
                id: destination
                width: form.panelWidth - 224
                fieldName: "diagnosticsPath"
                caption: "New .txt file (full path)"
                placeholder: "Choose a location or enter a full path"
                onTextChanged: form.feedback = ""
            }
            ActionKey {
                anchors.bottom: parent.bottom
                width: 148
                text: "Browse…"
                framed: true
                onClicked: app.desktopService.choosePath("diagnostics", destination.text)
            }
        }
        Row {
            spacing: 16
            ActionKey {
                objectName: "saveDiagnostics"
                text: "Save report"
                enabled: !!form.report && !!destination.text.trim()
                opacity: enabled ? 1 : 0.5
                framed: true
                ink: "#11243a"
                fill: app.mint
                onClicked: {
                    form.saved = app.desktopService.saveDiagnostics(destination.text.trim(), form.report);
                    form.feedback = form.saved ? "Report saved." : "Choose a new .txt filename in a writable folder. Existing files are never replaced.";
                }
            }
            ActionKey {
                objectName: "refreshDiagnostics"
                text: "Refresh"
                framed: true
                onClicked: form.refresh()
            }
        }
        LabelText {
            objectName: "diagnosticsFeedback"
            width: parent.width
            color: form.saved ? app.mint : "#ffccaa"
            wrapMode: Text.Wrap
            text: form.feedback
            px: 19
        }
    }
}
