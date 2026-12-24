import QtQuick

// Never pass a report click through to the containing Listen button.
Flow {
    id: feedback
    required property string gameId
    required property var feed
    // The host owns the choice because live data can recreate this delegate.
    required property bool expanded
    signal edit(string station)
    spacing: 6
    ActionKey {
        objectName: "broadcastNote-" + feedback.feed.station
        text: feedback.expanded ? qsTr("Cancel") : feedback.feed.issue ? qsTr("Clear flag") : qsTr("Wrong broadcast?")
        hint: qsTr("%1 · %2 · Only on this device, for this game").arg(text).arg(feedback.feed.name)
        ink: app.mint
        height: 38
        px: 18
        onClicked: {
            if (feedback.feed.issue)
                app.session.radio.flag(feedback.gameId, feedback.feed.station, "");
            else
                feedback.edit(feedback.expanded ? "" : feedback.feed.station);
        }
    }
    Repeater {
        model: feedback.expanded ? ["program", "region"] : []
        ActionKey {
            required property string modelData
            objectName: "broadcastFlag-" + feedback.feed.station + "-" + modelData
            text: modelData === "program" ? qsTr("Different program") : qsTr("Region blocked")
            hint: qsTr("%1 · %2 · Only on this device, for this game").arg(text).arg(feedback.feed.name)
            height: 38
            px: 17
            framed: true
            onClicked: app.session.radio.flag(feedback.gameId, feedback.feed.station, modelData)
        }
    }
    LabelText {
        visible: feedback.expanded
        width: parent.width
        text: qsTr("For this game on this device only. Playback and existing bookings stay as they are.")
        wrapMode: Text.Wrap
        px: 17
        color: "#c4d5e2"
    }
}
