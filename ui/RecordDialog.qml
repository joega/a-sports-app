import QtQuick
import "RecordForms.js" as Forms
import "ScheduleChanges.js" as Changes

SportsDialog {
    id: form
    panelWidth: 1250
    panelHeight: Math.max(820, fields.implicitHeight + 126)
    title: reviewed ? "Review recording" : manual ? "Record now" : draft.id ? "Edit schedule" : "Schedule a recording"
    readonly property var dvr: app.dvr
    readonly property var draft: dvr.draft
    readonly property bool privateTitle: !!draft.id && !!dvr.masked
    readonly property bool manual: draft.mode === "now"
    property bool weekly: draft.mode === "weekly" || (!!draft.id && !draft.mode)
    property bool armed: draft.enabled ?? true
    // Existing protections live in the radio profile. Editing the schedule
    // must not add protection to an unprotected game.
    property bool protect: !draft.id
    property bool overtime: !!draft.autoExtend
    readonly property bool gameSchedule: !!draft.gameId && !manual && !weekly
    property var selectedDays: Array.from(draft.weekdays || [])
    property string stationId: draft.stationId || ""
    readonly property var station: app.session.catalog.stations[stationId]
    readonly property var info: gameSchedule && draft.id ? Changes.inspect(app, draft) : null
    property double acknowledgedStart: draft.originalStartMs || (draft.id ? Changes.bookedStart(draft) || 0 : 0)
    readonly property double changed: !gameSchedule ? 0 : draft.id
        ? (info?.start && info.start !== acknowledgedStart ? info.start : 0)
        : dvr.changedStart({gameId: draft.gameId, originalStartMs: acknowledgedStart})
    readonly property var newWindow: changed ? movedWindow() : null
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
    readonly property var listings: !gameSchedule ? [] : draft.id ? info?.listings ?? [] : dvr.listedStations(draft.gameId)
    readonly property string alternative: listings.includes(stationId) ? "" : listings[0] || ""
    property string initialListings
    Component.onCompleted: initialListings = JSON.stringify(listings)
    readonly property bool listingChanged: gameSchedule && initialListings !== JSON.stringify(listings)
    readonly property string signature: JSON.stringify([row, changed, info?.status, info?.start, listings, gameSchedule && overtime])
    readonly property bool reviewed: !!review && submitted === signature
    readonly property string warning: reviewed && review.preflight ? Forms.warning(review.preflight) : ""
    readonly property bool expired: reviewed && armed && !review.schedule.nextCaptureEnd
    readonly property var shorter: reviewed && !expired ? Forms.shorterWindow(row, review.preflight) : null
    onSignatureChanged: review = null

    function chooseStation(id) {
        if (showTitle.text === station?.name)
            showTitle.text = "";
        stationId = id;
    }

    function movedWindow() {
        const first = Forms.clock(start.text), last = Forms.clock(end.text);
        const duration = (last - first + 1440) % 1440;
        if (first < 0 || last < 0 || !duration || duration > 720)
            return null;
        const timezone = zone.text.trim();
        if (timezone === "UTC") {
            const begin = new Date(changed).toISOString();
            return {date: begin.slice(0, 10), startTime: begin.slice(11, 16),
                endTime: new Date(changed + duration * 60000).toISOString().slice(11, 16)};
        }
        const window = dvr.service?.gameWindow(changed, duration, timezone);
        return window?.date ? window : null;
    }

    function useNewTime() {
        const proposed = newWindow, next = changed;
        if (!proposed)
            return;
        dateField.text = proposed.date;
        start.text = proposed.startTime;
        end.text = proposed.endTime;
        acknowledgedStart = next;
    }

    function submit() {
        if (changed || problem || pending || dvr.busy || expired)
            return;
        const action = manual ? "record" : reviewed ? "schedule" : "preflight";
        const schedule = manual ? {stationId, label: row.label} : Object.assign({}, row, {
            preRollSeconds: Number(early.text), postRollSeconds: Number(late.text)
        });
        if (gameSchedule) {
            schedule.gameId = draft.gameId;
            schedule.autoExtend = overtime;
        }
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
        fill: selected ? app.accentFill(0x32, "#323fcfbd") : "transparent"
        framed: true
        px: 19
        height: 43
        Accessible.checked: selected
        Accessible.role: Accessible.CheckBox
    }
    component PaddingChoices: Row {
        id: paddingChoices
        required property var field
        spacing: 6
        Repeater {
            model: [0, 5, 15, 30]
            Choice {
                required property int modelData
                selected: !!paddingChoices.field.text && Number(paddingChoices.field.text) === modelData * 60
                text: modelData + "m"
                hint: modelData + " minutes"
                width: 66
                height: 36
                px: 17
                onClicked: paddingChoices.field.text = String(modelData * 60)
            }
        }
    }
    Column {
        width: 574
        height: parent.height
        spacing: 14
        Note {
            readonly property bool issue: !!app.stationHealth?.failed(form.stationId)
            color: issue ? "#ffccaa" : "#c4d5e2"
            text: issue ? qsTr("Last check failed. Review the station before recording.")
                        : qsTr("Choose a station without changing what’s playing.")
        }
        StationList {
            objectName: "recordStationList"
            width: parent.width
            height: parent.height - 170 - (broadcast.visible ? broadcast.height + parent.spacing : 0)
            pairing: true
            selected: form.stationId
            onChosen: id => form.chooseStation(id)
        }
        Column {
            id: broadcast
            width: parent.width
            spacing: 8
            visible: !!form.alternative || form.listingChanged
            Note {
                objectName: "recordBroadcastNotice"
                color: "#ffccaa"
                text: (form.listingChanged ? qsTr("Broadcast options changed. ") : "")
                    + (form.alternative ? qsTr("Also listed for this game: %1. Keep your selection or switch below.")
                        .arg(app.session.catalog.stations[form.alternative]?.name ?? "")
                        : qsTr("Check the selected station before saving."))
            }
            ActionKey {
                objectName: "useListedStation"
                text: qsTr("Use listed station")
                visible: !!form.alternative
                framed: true
                px: 18
                onClicked: form.chooseStation(form.alternative)
            }
        }
        Note {
            text: form.dvr.managed ? "The login recorder can finish after you quit. Stay signed in and keep the computer awake."
                : "Keep the app running and the computer awake through the end of the recording. Quitting stops the recorder."
        }
        Note {
            visible: !!form.draft.gameId
            text: "The online stream may not carry this game."
        }
    }
    Column {
        id: fields
        x: 604
        width: parent.width - x
        spacing: 9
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
                color: app.mint
                // Match the recorder's nominal 24 kbit/s VBR estimate.
                text: form.problem ? "" : "From now until " + Qt.formatDateTime(new Date(form.now + Number(minutes.text) * 60000), "ddd MMM d, HH:mm t")
                    + "  ·  ~" + Math.ceil(Number(minutes.text) * 60 * 3000 / Forms.MiB) + "\u00a0MiB"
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
        Row {
            visible: !form.manual
            spacing: 12
            PaddingChoices { field: early }
            PaddingChoices { field: late }
        }
        Flow {
            width: parent.width
            spacing: 8
            visible: !!form.draft.gameId
            Choice {
                visible: form.gameSchedule
                objectName: "gameOvertime"
                text: form.overtime ? qsTr("Auto overtime · On") : qsTr("Auto overtime · Off")
                selected: form.overtime
                onClicked: form.overtime = !form.overtime
            }
            Choice {
                visible: !form.draft.id || !form.dvr.masked
                text: "Protect game from spoilers"
                selected: form.protect
                onClicked: form.protect = !form.protect
            }
        }
        Note {
            visible: form.gameSchedule && form.overtime
            text: qsTr("Keep the app open. Fresh game updates can add up to 2 hours. A confirmed final starts the padding, even if the game ends early.")
        }
        Note {
            visible: !form.manual && !form.reviewed && !form.problem && !form.changed
            text: "Earlier end times finish the next day. Add up to 7,200 seconds (2 hours) on either side."
        }
        Note {
            objectName: "scheduleStatusChange"
            visible: !!text
            color: "#ffccaa"
            text: form.info?.status === "postponed" ? qsTr("Game postponed. You can pause this recording with the Enabled button.")
                : form.info?.status === "canceled" ? qsTr("Game canceled. You can pause this recording with the Enabled button.") : ""
        }
        Note {
            objectName: "gameTimeChange"
            visible: !!form.changed
            color: "#ffccaa"
            bold: true
            text: !form.changed ? "" : (form.draft.id ? qsTr("Game starts %1 · Booked for %2") : qsTr("Game starts %1 · Previously %2"))
                .arg(Qt.formatDateTime(new Date(form.changed), "MMM d, HH:mm t"))
                .arg(Qt.formatDateTime(new Date(form.info?.booked ?? form.acknowledgedStart), "MMM d, HH:mm t"))
                + (form.newWindow ? "" : qsTr(" · Check the time zone and duration, or edit the times manually."))
        }
        Row {
            visible: !!form.changed
            spacing: 12
            ActionKey {
                objectName: "useNewGameTime"
                text: "Use new game time"
                enabled: !!form.newWindow
                opacity: enabled ? 1 : 0.5
                framed: true
                px: 20
                onClicked: form.useNewTime()
            }
            ActionKey {
                objectName: "keepGameTimes"
                text: "Keep my times"
                framed: true
                px: 20
                onClicked: form.acknowledgedStart = form.changed
            }
        }
        Note {
            objectName: "recordWindow"
            visible: form.reviewed && !form.expired
            color: app.mint
            text: !form.reviewed ? "" : !form.armed ? "Paused · No capture until enabled"
                : "With padding  " + Qt.formatDateTime(new Date(form.review.schedule.nextCaptureStart), "MMM d HH:mm:ss t")
                + " – " + Qt.formatDateTime(new Date(form.review.schedule.nextCaptureEnd), "MMM d HH:mm:ss t")
                + "  ·  ~" + Math.ceil(form.review.preflight.estimatedBytes / Forms.MiB) + "\u00a0MiB"
        }
        Note {
            objectName: "recordWarning"
            color: "#ffccaa"
            visible: !!text
            text: form.problem || form.dvr.error || (form.expired ? "No upcoming recording. Check the date and times." : form.warning)
        }
        Flow {
            width: parent.width
            spacing: 8
            visible: !!form.warning && !form.expired
            enabled: !form.pending && !form.dvr.busy
            ActionKey {
                objectName: "reviewNoPadding"
                text: qsTr("Remove padding")
                visible: Number(early.text) > 0 || Number(late.text) > 0
                framed: true
                px: 18
                onClicked: {
                    early.text = "0";
                    late.text = "0";
                }
            }
            ActionKey {
                objectName: "reviewShorter"
                visible: !!form.shorter
                text: qsTr("Try %1 min").arg(form.shorter?.minutes ?? 0)
                framed: true
                px: 18
                onClicked: end.text = form.shorter.end
            }
            ActionKey {
                objectName: "reviewTimes"
                text: qsTr("Edit times")
                framed: true
                px: 18
                onClicked: start.focusInput()
            }
        }
        ActionKey {
            objectName: "submitRecording"
            text: form.manual ? "Start recording" : !form.reviewed ? "Review recording"
                : form.warning ? "Save despite warning" : "Save schedule"
            enabled: !form.changed && !form.problem && !form.pending && !form.dvr.busy && !form.expired
            opacity: enabled ? 1 : 0.5
            framed: true
            fill: app.mint
            ink: "#11243a"
            onClicked: form.submit()
        }
    }
}
