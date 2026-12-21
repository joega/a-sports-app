import QtQuick

// A shortcut is never an instruction to start playing. Only an explicit
// reconnect asks the helper to locate this receiver or read the OS vault.
QtObject {
    id: outputs
    required property var owner
    readonly property var service: owner.audioService
    readonly property bool enabled: owner.liveMode && !!owner.profile
    readonly property var settings: enabled ? owner.profile.settings : ({})
    readonly property var saved: Array.from(settings.rememberedOutputs ?? [])
    readonly property string current: service?.outputId ?? ""
    readonly property var row: saved.find(d => d.id === current)
    readonly property var device: service?.outputDevices.find(d => d.id === current)
    readonly property string currentName: !current ? "System default" : device?.name || row?.name || "Output unavailable"
    readonly property bool remembered: !!row
    readonly property bool canRemember: enabled && !!device && !remembered && current !== "silent"
    readonly property bool busy: !!service?.outputBusy || !!storageId
    readonly property string error: problem || owner.outputError
    property string problem: ""
    property var temporary: ({})
    property string reconnectId: ""
    property bool renewed: false
    property string storageId: ""
    property bool hadKey: false
    readonly property int delayMs: delayFor(current)

    function delayFor(id) {
        if (!id)
            return settings.defaultDelayMs ?? 0;
        return saved.find(d => d.id === id)?.delayMs ?? temporary[id] ?? 0;
    }
    function save(rows) {
        if (owner.session.save({rememberedOutputs: rows}))
            return true;
        problem = "Could not save output preferences.";
        return false;
    }
    function select(id) {
        if (busy)
            return;
        problem = "";
        if (enabled)
            service.chooseOutput(id, delayFor(id), false);
        else
            service.selectOutput(id);
    }
    function reconnect(id) {
        const target = saved.find(d => d.id === id);
        if (busy || !target || !service.ready)
            return;
        problem = "";
        reconnectId = id;
        renewed = false;
        service.reconnectOutput(id, target.delayMs, !!target.paired);
    }
    function setDelay(ms) {
        if (!enabled || busy || !Number.isInteger(ms) || ms < 0 || ms > 30000 || ms % 100)
            return;
        problem = "";
        if (!current) {
            if (!owner.session.save({defaultDelayMs: ms}))
                return;
        } else if (remembered) {
            if (!save(saved.map(d => d.id === current ? Object.assign({}, d, {delayMs: ms}) : d)))
                return;
        } else {
            temporary = Object.assign({}, temporary, {[current]: ms});
        }
        protectDelayedGame(ms);
        service.setSyncDelay(current, ms);
    }
    function remember() {
        if (!canRemember || busy)
            return;
        problem = "";
        if (saved.length >= 12) {
            problem = "Forget a saved output first. You can keep up to 12.";
            return;
        }
        const entry = {id: current, name: currentName, delayMs};
        if (save([entry].concat(saved)) && service.outputPaired)
            storePairing(entry);
    }
    function storePairing(entry) {
        // Mark a possible vault entry before writing it, so even an interrupted
        // save can be cleaned up without having to find the TV again.
        hadKey = !!entry.paired;
        if (!hadKey && !save(saved.map(d => d.id === entry.id ? Object.assign({}, d, {paired:true}) : d)))
            return;
        storageId = entry.id;
        if (!service.manageAirplay(entry.id, false, hadKey))
            storageFinished(entry.id, false, false);
    }
    function forget(id) {
        const entry = saved.find(d => d.id === id);
        if (!entry || busy)
            return;
        problem = "";
        if (id.startsWith("airplay-")) {
            storageId = id;
            if (!service.manageAirplay(id, true, !!entry.paired))
                storageFinished(id, true, false);
        } else {
            remove(id);
        }
    }
    function remove(id) {
        const previous = delayFor(id);
        if (!save(saved.filter(d => d.id !== id)))
            return;
        const rest = Object.assign({}, temporary);
        delete rest[id];
        // Forget never interrupts the currently playing stream.
        if (current === id)
            rest[id] = previous;
        temporary = rest;
    }
    function storageFinished(id, forget, ok) {
        if (id !== storageId)
            return;
        storageId = "";
        if (forget) {
            if (ok)
                remove(id);
            else
                problem = "Could not clear the pairing. Unlock the system keyring and try Forget again.";
        } else if (!ok) {
            if (!hadKey)
                save(saved.map(d => d.id === id ? Object.assign({}, d, {paired:false}) : d));
            problem = "Output saved. Pairing could not be saved in the system keyring.";
        }
    }
    function restoreDefault() {
        if (enabled && service?.ready && !current && delayMs)
            service.setSyncDelay("", delayMs);
    }
    Component.onCompleted: restoreDefault()
    // Protection writes the same profile that supplies the delay binding.
    // Trigger it from edits and route changes, outside that binding.
    function protectDelayedGame(ms) {
        if (enabled && ms && owner.session?.radio.linkedKey)
            owner.session.radio.protect(owner.session.radio.linkedKey);
    }
    onCurrentChanged: protectDelayedGame(delayFor(current))
    readonly property Connections events: Connections {
        target: outputs.service
        function onReadyChanged() {
            if (outputs.service.ready)
                outputs.restoreDefault();
            else {
                outputs.reconnectId = "";
                outputs.storageId = "";
            }
        }
        function onOutputChanged() {
            if (!outputs.reconnectId)
                return;
            if (outputs.service.pairingId === outputs.reconnectId)
                outputs.renewed = true;
            if (outputs.service.outputBusy || outputs.service.pairingId)
                return;
            const id = outputs.reconnectId;
            outputs.reconnectId = "";
            const entry = outputs.saved.find(d => d.id === id);
            if (entry && outputs.current === id && outputs.service.outputPaired && (outputs.renewed || !entry.paired))
                outputs.storePairing(entry);
        }
        function onAirplayStorageFinished(id, forget, ok) {
            outputs.storageFinished(id, forget, ok);
        }
    }
}
