import QtQuick
import QtQuick.Controls.Basic

// Consult the active import's original backup only when this panel opens.
// A saved value (including false, or a reset to default teams) wins.
Column {
    id: review
    spacing: 14
    property var report: ({})
    property bool applied: false
    readonly property var catalog: app.session.catalog
    readonly property var prefs: app.daily.prefs
    readonly property var patch: {
        const saved = report.settings ?? {};
        const changes = {};
        for (const key of ["tickerPosition", "tickerSpeed", "startAlerts", "closeAlerts"])
            if (saved[key] !== undefined && prefs[key] === undefined)
                changes[key] = saved[key];
        // Earlier versions wrote 0 for unsupported leads as well as Off.
        // Preserve the switch either way. Never replace a chosen duration.
        if (saved.reminderMinutes === 60 && !prefs.reminderMinutes && prefs.reminders === undefined) {
            changes.reminderMinutes = 60;
            changes.reminders = app.daily.reminders;
        }
        if (saved.teamAlerts && prefs.teamAlerts === undefined) {
            const teams = {};
            for (const id of catalog.favoriteTeams)
                if (saved.teamAlerts[id])
                    teams[id] = saved.teamAlerts[id];
            if (Object.keys(teams).length)
                changes.teamAlerts = teams;
        }
        return changes;
    }
    readonly property var lines: {
        const rows = [];
        const labels = {tickerPosition: "Ticker edge", tickerSpeed: "Scroll speed",
                        startAlerts: "Game starts", closeAlerts: "Close games"};
        for (const [key, label] of Object.entries(labels)) {
            const value = patch[key];
            if (value !== undefined)
                rows.push([label, typeof value === "boolean" ? (value ? "On" : "Off") : value]);
        }
        if (patch.reminderMinutes)
            rows.push(["Reminder time", "60 min · " + (patch.reminders ? "On" : "Off")]);
        const names = {startAlerts: "Starts", scoreAlerts: "Scores", closeAlerts: "Close",
                       finalAlerts: "Finals", reminders: "Reminders"};
        for (const [team, flags] of Object.entries(patch.teamAlerts ?? {}))
            rows.push([catalog.teams[team]?.name || team,
                       Object.keys(names).filter(key => flags[key]).map(key => names[key]).join(", ") || "All off"]);
        return rows;
    }
    Component.onCompleted: report = app.migration?.reviewSports() ?? ({})
    LabelText {
        bold: true
        text: review.report.source ? review.report.source + " backup" : "Earlier imports"
    }
    LabelText {
        width: parent.width
        wrapMode: Text.Wrap
        px: 20
        color: review.report.error ? "#ffbb88" : "#c4d5e2"
        text: review.report.error || (review.applied ? "Settings saved. Your existing choices are unchanged."
            : !review.report.source ? "There’s no active Sportray backup to review."
            : !review.lines.length ? "There are no unclaimed settings in this backup."
            : "These settings were unavailable in earlier imports. Your saved choices take priority. Applying them won’t switch on the ticker or alerts.")
    }
    ListView {
        id: list
        width: parent.width
        height: Math.min(contentHeight, 258)
        clip: true
        model: review.lines
        activeFocusOnTab: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: Row {
            required property var modelData
            width: list.width - 18
            height: 50
            LabelText { text: parent.modelData[0]; width: 258; height: parent.height; px: 20 }
            LabelText {
                text: parent.modelData[1]
                width: parent.width - 258
                height: parent.height
                px: 20
                color: app.mint
                horizontalAlignment: Text.AlignRight
            }
        }
    }
    ActionKey {
        objectName: "disableReviewAlerts"
        visible: !!review.lines.length && app.daily.alerts
        text: qsTr("Turn off game alerts")
        framed: true
        onClicked: app.daily.setOption("alerts", false)
    }
    ActionKey {
        objectName: "applySportsReview"
        visible: !!review.lines.length
        enabled: !app.daily.alerts
        text: enabled ? "Apply listed settings" : qsTr("Turn off game alerts before applying these settings")
        width: parent.width
        ink: enabled ? app.mint : "#c4d5e2"
        framed: true
        onClicked: review.applied = app.session.save(review.patch)
    }
}
