import QtQuick

ActionKey {
    visible: !!app.audioService
    objectName: visible ? "outputButton" : ""
    glyph: app.audioService?.outputId.startsWith("cast-") ? "cast"
           : app.audioService?.outputId.startsWith("sonos-") ? "speaker"
           : app.audioService?.outputId.startsWith("airplay-") ? "airplay" : "headphones"
    ink: app.audioService?.outputId ? app.mint : "white"
    iconSize: 28
    width: 46
    height: width
    hint: {
        const service = app.audioService;
        const selected = service?.outputDevices.find(d => d.id === service.outputId);
        return selected ? "Audio output · " + selected.name.replace(/</g, "‹") : "Choose audio output";
    }
    onClicked: {
        app.outputOrigin = this;
        app.overlay = "Outputs";
    }
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
}
