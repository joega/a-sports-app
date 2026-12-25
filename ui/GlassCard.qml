import QtQuick
import Sports 1.0

Frost {
    id: card
    property SceneBackdrop backdrop: app.backdrop
    radius: app.compact ? 11 : app.design.panelRadius
    property color tint: app.highContrast ? "#112438" : backdrop.cardTint
    // A solid panel keeps contrast constant and needs no repaint during fades.
    fillTint: app.highContrast ? Qt.rgba(tint.r, tint.g, tint.b, 1) : tint
    frostSample: app.highContrast ? backdrop.emptySample : backdrop.current.sample
    // The second photo can be decoding while the current scene is still static.
    // Do not invalidate a pane or map a second crop until the first blended frame.
    readonly property bool blending: !app.highContrast && backdrop.blend > 0
    incoming: blending ? backdrop.incoming.sample : backdrop.emptySample
    blend: app.highContrast ? 0 : backdrop.blend
    region: app.highContrast ? Qt.rect(0, 0, 0, 0) : crop(backdrop.currentFrame)
    incomingRegion: blending ? crop(backdrop.incoming.frame) : Qt.rect(0, 0, 0, 0)

    function crop(frame) {
        if (!frame.width || !frame.height)
            return Qt.rect(0, 0, 0, 0);
        // Track position changes during layout as well as resizes. Frozen
        // demo captures retain their original first-layout sampling.
        const box = !backdrop.synchronous && card.parent
            ? card.parent.mapToItem(backdrop, x, y, width, height)
            : card.mapToItem(backdrop, 0, 0, width, height);
        return Qt.rect((box.x - frame.x) / frame.width, (box.y - frame.y) / frame.height,
                       box.width / frame.width, box.height / frame.height);
    }
}
