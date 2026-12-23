pragma ComponentBehavior: Bound
import QtQuick

SportsDialog {
    id: form
    title: qsTr("Profile backups")
    panelWidth: 860
    panelHeight: content.implicitHeight + 126
    property var rows: app.profile.backups()
    property var review: null
    property string feedback: app.profile.backupError()

    function date(row) {
        return Qt.formatDateTime(new Date(row.time), "MMM d, yyyy · HH:mm:ss")
    }
    function counts(row) {
        return [
            row.teams === 1 ? qsTr("1 team") : qsTr("%1 teams").arg(row.teams),
            row.favorites === 1 ? qsTr("1 favorite station") : qsTr("%1 favorite stations").arg(row.favorites),
            row.custom === 1 ? qsTr("1 custom station") : qsTr("%1 custom stations").arg(row.custom)
        ].join(" · ")
    }
    function recover() {
        app.session.flushVolume()
        feedback = app.dvr.committing ? qsTr("Wait for the recorder change to finish.")
                                      : app.updateBlockReason()
        if (feedback)
            return
        if (app.profile.restoreBackup(review.id)) {
            app.quitApp(true)
            return
        }
        feedback = app.profile.backupError()
        review = null
        rows = app.profile.backups()
    }
    component Note: LabelText {
        width: parent.width
        px: 20
        wrapMode: Text.Wrap
        color: "#c4d5e2"
    }
    component Button: ActionKey {
        framed: true
        px: 19
    }
    Column {
        id: content
        width: parent.width
        spacing: 14
        Note {
            text: qsTr("Keep up to eight automatic copies on this device. They include favorites, settings and private custom stream addresses. Recordings and library metadata are separate.")
        }
        Note {
            visible: !!text
            text: form.feedback
            color: app.mint
        }
        Column {
            visible: !form.review
            width: parent.width
            spacing: 8
            Row {
                width: parent.width
                LabelText {
                    height: save.height
                    width: parent.width - save.width
                    text: form.rows.length ? qsTr("Verified copies · newest first") : qsTr("No verified copies")
                    bold: true
                }
                Button {
                    id: save
                    objectName: "profileBackupNow"
                    text: qsTr("Back up now")
                    onClicked: {
                        app.session.flushVolume()
                        form.feedback = app.profile.backupNow() ? qsTr("Backup is up to date.") : app.profile.backupError()
                        form.rows = app.profile.backups()
                    }
                }
            }
            Repeater {
                model: form.rows
                Row {
                    id: row
                    required property int index
                    required property var modelData
                    width: parent.width
                    Column {
                        width: parent.width - preview.width
                        LabelText {
                            width: parent.width
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 18
                            text: form.date(row.modelData) + (row.modelData.current ? qsTr("  ·  Matches current profile") : "")
                            color: row.modelData.current ? app.mint : "white"
                            px: 21
                        }
                        Note { text: form.counts(row.modelData); px: 18 }
                    }
                    Button {
                        id: preview
                        objectName: "profileBackupPreview" + row.index
                        text: qsTr("Preview")
                        hint: qsTr("Preview backup %1 from %2").arg(row.index + 1).arg(form.date(row.modelData))
                              + " · " + form.counts(row.modelData)
                              + (row.modelData.current ? qsTr(" · Matches current profile") : "")
                        onClicked: {
                            app.session.flushVolume()
                            if (app.profile.previewBackup(row.modelData.id)) {
                                form.feedback = ""
                                form.review = app.profile.backups().find(copy => copy.id === row.modelData.id)
                                cancel.forceActiveFocus()
                            } else {
                                form.feedback = app.profile.backupError()
                            }
                        }
                    }
                }
            }
        }
        Column {
            width: parent.width
            visible: !!form.review
            spacing: 14
            LabelText {
                bold: true
                text: form.review ? qsTr("Restore %1?").arg(form.date(form.review)) : ""
            }
            Note { text: form.review ? form.counts(form.review) : "" }
            Note {
                text: form.review?.current ? qsTr("Matches your current profile.")
                    : qsTr("Changes since this backup include %1.").arg(form.review?.changes ?? "")
                color: app.mint
            }
            Note {
                text: qsTr("This replaces your current favorites, custom stations and settings, including newer edits. A copy of the current profile will be kept. Current recording rules and alert history stay in place. The app will restart.")
            }
            Row {
                spacing: 16
                Button {
                    id: cancel
                    text: qsTr("Cancel")
                    onClicked: {
                        form.review = null
                        form.feedback = ""
                        save.forceActiveFocus()
                    }
                }
                Button {
                    objectName: "profileBackupRestore"
                    text: qsTr("Restore and restart")
                    onClicked: form.recover()
                }
            }
        }
    }
}
