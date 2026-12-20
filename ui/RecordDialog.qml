import QtQuick
import "RecordForms.js" as Forms

SportsDialog {
    id: form
    panelWidth: 1250
    panelHeight: 900
    title: manual ? "Record now" : draft.id ? "Edit schedule" : "Schedule a recording"
    readonly property var dvr: app.dvr
    readonly property var draft: dvr.draft
    readonly property bool privateTitle: !!draft.id && !!dvr.masked
    readonly property bool manual: draft.mode === "now"
    property bool weekly: draft.mode === "weekly" || (!!draft.id && !draft.mode)
    property bool armed: draft.enabled ?? true
    property bool protect: true
    property var selectedDays: Array.from(draft.weekdays || [])
    property string stationId: draft.stationId || ""
    readonly property var station: app.session.catalog.stations[stationId]
    readonly property double changed: draft.gameId ? dvr.changedStart(draft) : 0
    property double now: Date.now()
    property string pending: ""
    property string submitted: ""
    property var review: null
    readonly property var row: ({
        id: draft.id || "", stationId: station ? stationId : "",
        label: showTitle.text.trim() || (privateTitle ? draft.label : "") || station?.name || "",
        kind: manual ? "now" : weekly ? "weekly" : "once",
        enabled: armed, weekdays: weekly ? selectedDays : [], date: weekly ? "" : dateField.text,
        startTime: start.text, endTime: end.text, timezone: zone.text.trim(),
        preRollSeconds: early.text, postRollSeconds: late.text
    })
    readonly property string problem: Forms.validate(row, minutes.text)
    readonly property string signature: JSON.stringify([row, changed])
    readonly property bool reviewed: !!review && submitted === signature
    readonly property string warning: reviewed && review.preflight ? Forms.warning(review.preflight) : ""
    readonly property bool expired: reviewed && armed && !review.schedule.nextCaptureEnd
    onSignatureChanged: review = null

    function submit() {
        if (problem || pending || dvr.busy || expired)
            return;
        const action = manual ? "record" : reviewed ? "schedule" : "preflight";
        const schedule = manual ? {stationId, label: row.label} : Object.assign({}, row, {
            preRollSeconds: Number(early.text), postRollSeconds: Number(late.text)
        });
        const fields = {schedule};
        if (manual)
            fields.durationMinutes = Number(minutes.text);
        else if (reviewed) {
            fields.revision = review.revision;
            fields.protectGame = !!draft.gameId && protect;
        }
        pending = action;
        submitted = signature;
        if (!dvr.send(action, fields))
            pending = "";
    }
    Connections {
        target: form.dvr
        function onCompleted(action, success) {
            if (action !== form.pending)
                return;
            form.pending = "";
            form.review = null;
            if (!success)
                return;
            if (action === "preflight") {
                if (form.signature === form.submitted)
                    form.review = form.dvr.preview;
            } else {
                form.dvr.showLibrary(form.manual ? "Recordings" : "Schedules");
            }
        }
    }
    Timer { running: form.manual; interval: 15000; repeat: true; onTriggered: form.now = Date.now() }

    component Note: LabelText {
        width: parent.width
        wrapMode: Text.Wrap
        color: "#c4d5e2"
        px: 19
    }
    component Choice: ActionKey {
        required property bool selected
        ink: selected ? app.mint : "white"
        fill: selected ? "#323fcfbd" : "transparent"
        framed: true
        px: 19
        height: 43
        Accessible.checked: selected
        Accessible.role: Accessible.CheckBox
    }
    Column {
        width: 574
        height: parent.height
        spacing: 14
        Note { text: "Choose a station without changing what’s playing." }
        StationList {
            objectName: "recordStationList"
            width: parent.width
            height: parent.height - (form.changed ? 275 : 165)
            pairing: true
            selected: form.stationId
            onChosen: id => {
                if (showTitle.text === form.station?.name)
                    showTitle.text = "";
                form.stationId = id;
            }
        }
        Note {
            text: form.dvr.managed ? "The login recorder can finish after you quit. Stay signed in and keep the computer awake."
                : "Keep the app running and the computer awake through the end of the recording. Quitting stops the recorder."
        }
        Note {
            objectName: "gameTimeChange"
            visible: !!form.changed
            color: "#ffccaa"
            text: form.changed ? "Game moved to " + Qt.formatDateTime(new Date(form.changed), "MMM d, HH:mm t")
                + ". Review your times to keep them, or reload the matchup." : ""
        }
        ActionKey {
            visible: !!form.changed
            text: "Reload matchup"
            framed: true
            onClicked: form.dvr.openRecord("once", form.stationId, form.draft.gameId)
        }
        Note {
            visible: !!form.draft.gameId
            text: "The online stream may not carry this game."
        }
    }
    Column {
        x: 604
        width: parent.width - x
        spacing: 12
        LabelText {
            width: parent.width
            bold: true
            color: app.mint
            text: form.station?.name || "Choose a station"
        }
        RecordField {
            id: showTitle
            width: parent.width
            caption: "Recording title"
            fieldName: "recordTitle"
            text: form.privateTitle ? "" : form.draft.label || ""
            maximumLength: 256
            placeholder: form.privateTitle ? "Title hidden · Leave blank to keep it" : form.station?.name || ""
        }
        Column {
            visible: form.manual
            width: parent.width
            spacing: 18
            RecordField {
                id: minutes
                fieldName: "recordMinutes"
                width: parent.width
                caption: "Duration in minutes (1–720)"
                text: String(form.draft.durationMinutes ?? 60)
            }
            Row {
                spacing: 10
                Repeater {
                    model: [15, 30, 60, 180]
                    Choice {
                        required property int modelData
                        text: modelData + " min"
                        selected: Number(minutes.text) === modelData
                        onClicked: minutes.text = String(modelData)
                    }
                }
            }
            Note {
                visible: !form.problem
                text: form.problem ? "" : "Ends around " + Qt.formatDateTime(new Date(form.now + Number(minutes.text) * 60000), "ddd MMM d, HH:mm t")
            }
            Note { text: form.dvr.state.activeCount + " of " + form.dvr.settings.concurrency + " recording slots in use" }
        }
        Row {
            visible: !form.manual
            spacing: 10
            Choice { text: "Once"; selected: !form.weekly; onClicked: form.weekly = false }
            Choice { objectName: "scheduleWeekly"; text: "Weekly"; selected: form.weekly; onClicked: form.weekly = true }
            Choice {
                objectName: "scheduleEnabled"
                text: form.armed ? "Enabled" : "Paused"
                selected: form.armed
                onClicked: form.armed = !form.armed
            }
        }
        RecordField {
            id: dateField
            visible: !form.manual && !form.weekly
            width: parent.width
            fieldName: "scheduleDate"
            caption: "Date (YYYY-MM-DD)"
            text: form.draft.date || ""
        }
        Row {
            spacing: 6
            visible: !form.manual && form.weekly
            Repeater {
                model: [1, 2, 3, 4, 5, 6, 0]
                Choice {
                    required property int modelData
                    objectName: "scheduleDay" + modelData
                    width: 77
                    text: Forms.days[modelData]
                    selected: form.selectedDays.includes(modelData)
                    onClicked: form.selectedDays = selected ? form.selectedDays.filter(d => d !== modelData)
                                                          : form.selectedDays.concat([modelData])
                }
            }
        }
        Row {
            visible: !form.manual
            spacing: 12
            RecordField { id: start; width: 124; fieldName: "scheduleStart"; caption: "Start (HH:mm)"; text: form.draft.startTime || "" }
            RecordField { id: end; width: 124; fieldName: "scheduleEnd"; caption: "End (HH:mm)"; text: form.draft.endTime || "" }
            RecordField { id: zone; width: 310; fieldName: "scheduleZone"; caption: "Time zone"; text: form.draft.timezone || "" }
        }
        Row {
            visible: !form.manual
            spacing: 12
            RecordField { id: early; width: 285; fieldName: "scheduleEarly"; caption: "Start early (seconds)"; text: String(form.draft.preRollSeconds ?? 0) }
            RecordField { id: late; width: 285; fieldName: "scheduleLate"; caption: "Overtime padding (seconds)"; text: String(form.draft.postRollSeconds ?? 0) }
        }
        Choice {
            visible: !!form.draft.gameId
            text: "Protect game from spoilers"
            selected: form.protect
            onClicked: form.protect = !form.protect
        }
        Note {
            visible: !form.manual && !form.reviewed && !form.problem
            text: "Earlier end times finish the next day. Add up to 7,200 seconds (2 hours) on either side."
        }
        Note {
            visible: form.reviewed && !form.expired
            color: app.mint
            text: !form.reviewed ? "" : !form.armed ? "Paused · No capture until enabled"
                : "With padding (local)  " + Qt.formatDateTime(new Date(form.review.schedule.nextCaptureStart), "MMM d HH:mm:ss")
                + " – " + Qt.formatDateTime(new Date(form.review.schedule.nextCaptureEnd), "MMM d HH:mm:ss")
                + "  ·  ~" + Math.ceil(form.review.preflight.estimatedBytes / Forms.MiB) + " MiB"
        }
        Note {
            objectName: "recordWarning"
            color: "#ffccaa"
            visible: !!text
            text: form.problem || form.dvr.error || (form.expired ? "No upcoming recording. Check the date and times." : form.warning)
        }
        ActionKey {
            objectName: "submitRecording"
            text: form.manual ? "Start recording" : !form.reviewed ? "Review recording"
                : form.changed ? "Keep my times and save" : form.warning ? "Save despite warning" : "Save schedule"
            enabled: !form.problem && !form.pending && !form.dvr.busy && !form.expired
            opacity: enabled ? 1 : 0.5
            framed: true
            fill: app.mint
            ink: "#11243a"
            onClicked: form.submit()
        }
    }
}
