import QtQuick
import Sports 1.0

Frost {
    id: card
    scene: app.scene
    radius: app.compact ? 11 : 21
    tint: app.highContrast ? "#ef112438" : app.scene === "arena" ? "#a5265279" : app.scene === "fenway" ? "#b41e3541" : "#b51d324b"
    region: {
        // Recalculate on resize, including a change of aspect ratio.
        const point = card.mapToItem(stage, 0, 0);
        return Qt.rect(point.x / stage.width, point.y / app.photoHeight, width / stage.width, height / app.photoHeight);
    }
}
