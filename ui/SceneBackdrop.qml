import QtQuick
import "SceneCatalog.js" as Catalog

Item {
    id: deck
    required property string requested
    required property bool motion
    property string treatment: scenePhotos.treatments[0].id
    property bool compact: false
    property bool synchronous: false
    property string cityFallback: "neutral"
    property bool missingCity: false

    property Layer current: first
    readonly property Layer incoming: current === first ? second : first
    property real blend: 0
    readonly property Layer displayedLayer: blend > 0 ? incoming : current
    readonly property string displayed: displayedLayer.key
    readonly property rect frame: displayedLayer.frame
    readonly property rect currentFrame: current.frame
    readonly property string tintPreset: displayedLayer.spec.tint
    // Team labels sit on the bright horizon when the skyline backs a score.
    readonly property color overlayTint: tintPreset === "city"
        ? (cityFallback === "neutral" ? "#11031725" : "#4c031725")
        : tintPreset === "basketball" ? "#69001523" : "#29001523"
    readonly property color cardTint: tintPreset === "arena" ? "#a5265279" : tintPreset === "fenway" ? "#b41e3541" : "#b51d324b"
    readonly property color playerTint: tintPreset === "arena" ? "#be103859" : "#bf132d40"
    property bool initialized: false

    // Treat the overlay stops too, so a monochrome sky stays neutral.
    function shade(color) {
        return scenePhotos.treatedColor(color, displayedLayer.treatment);
    }

    function crop(spec) {
        const w = Math.max(width, height * Math.max(compact ? 1.58 : 1.25, spec.aspect));
        const h = w / spec.aspect;
        const anchorX = compact ? (spec.compactX ?? 0.5) : 0.5;
        return Qt.rect((width - w) * anchorX, (height - h) * (compact ? spec.compactY : spec.fullY), w, h);
    }

    function select(key) {
        // Reuse the less visible slot on interruption. Clearing its source
        // cancels any pending Qt image request before the slot is reused.
        fade.stop();
        if (blend >= 0.5)
            current = incoming;
        blend = 0;
        incoming.clear();
        if (key === current.key && treatment === current.treatment)
            return;
        incoming.treatment = treatment;
        incoming.key = key;
        if (key === "neutral")
            ready();
        else
            incoming.photo.source = "image://scenes/" + incoming.resource;
    }

    function ready() {
        if (initialized && motion && !synchronous)
            fade.start();
        else
            finish();
    }

    function finish() {
        current = incoming;
        blend = 0;
        incoming.clear();
    }

    Component.onCompleted: {
        select(Catalog.get(requested).id);
        initialized = true;
    }
    onRequestedChanged: if (initialized) {
        missingCity = false;
        select(Catalog.get(requested).id);
    }
    onTreatmentChanged: if (initialized) select(Catalog.get(missingCity ? cityFallback : requested).id)
    // Radio and a game can request the same missing city back-to-back.
    onCityFallbackChanged: if (missingCity) select(Catalog.get(cityFallback).id)
    onMotionChanged: if (!motion && fade.running) {
        fade.stop();
        finish();
    }
    NumberAnimation {
        id: fade
        target: deck
        property: "blend"
        from: 0
        to: 1
        duration: 420
        easing.type: Easing.InOutSine
        onFinished: deck.finish()
    }

    component Layer: Item {
        id: slot
        property string key: "neutral"
        property string treatment: scenePhotos.treatments[0].id
        readonly property string resource: key + "/" + treatment
        readonly property var spec: Catalog.get(key)
        readonly property rect frame: deck.crop(spec)
        property alias photo: image
        property var sample: scenePhotos.sample("")
        anchors.fill: parent
        z: deck.current === slot ? 0 : 1
        opacity: deck.current === slot ? 1 : deck.blend

        function clear() {
            image.source = "";
            key = "neutral";
            sample = scenePhotos.sample("");
        }

        Rectangle {
            anchors.fill: parent
            visible: slot.key === "neutral"
            gradient: Gradient {
                GradientStop { position: 0; color: scenePhotos.treatedColor("#123654", slot.treatment) }
                GradientStop { position: 0.34; color: scenePhotos.treatedColor("#975970", slot.treatment) }
                GradientStop { position: 0.62; color: scenePhotos.treatedColor("#344661", slot.treatment) }
                GradientStop { position: 1; color: scenePhotos.treatedColor("#101e36", slot.treatment) }
            }
        }
        Image {
            id: image
            x: slot.frame.x
            y: slot.frame.y
            width: slot.frame.width
            height: slot.frame.height
            cache: false
            asynchronous: !deck.synchronous
            onStatusChanged: {
                if (slot !== deck.incoming || (status !== Image.Ready && status !== Image.Error))
                    return;
                if (status === Image.Error || sourceSize.width <= 1 || sourceSize.height <= 1) {
                    if (slot.spec.fallback === "sport") {
                        deck.missingCity = true;
                        deck.select(Catalog.get(deck.cityFallback).id);
                    } else {
                        deck.select(Catalog.get(slot.spec.fallback).id);
                    }
                    return;
                }
                slot.sample = scenePhotos.sample(slot.resource);
                deck.ready();
            }
        }
    }
    Layer { id: first }
    Layer { id: second }
}
