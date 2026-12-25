import QtQuick
import Sports 1.0

Frost {
    id: card
    property SceneBackdrop backdrop: app.backdrop
    radius: app.compact ? 11 : app.design.panelRadius
    tint: app.highContrast ? "#ef112438" : backdrop.cardTint
    frostSample: backdrop.current.sample
    incoming: backdrop.incoming.sample
    blend: backdrop.blend
    region: crop(backdrop.currentFrame)
    incomingRegion: crop(backdrop.incoming.frame)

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
