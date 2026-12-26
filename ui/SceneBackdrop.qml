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
    readonly property var emptySample: scenePhotos.sample("")
    // Keep exactly two photographs resident, even while browsing quickly.
    property string queuedScene: ""
    property real progress: 0
    readonly property real blend: (1 - Math.cos(progress * Math.PI)) / 2
    readonly property Layer displayedLayer: blend > 0 ? incoming : current
    readonly property string displayed: displayedLayer.key
    readonly property rect frame: displayedLayer.frame
    readonly property rect currentFrame: current.frame
    readonly property color overlayTint: mix(current.overlayTint, incoming.overlayTint)
    readonly property color cardTint: mix(current.cardTint, incoming.cardTint)
    readonly property color playerTint: mix(current.playerTint, incoming.playerTint)
    property bool initialized: false

    function mix(a, b) {
        if (!blend || a === b)
            return a;
        return Qt.rgba(a.r + (b.r - a.r) * blend, a.g + (b.g - a.g) * blend,
                       a.b + (b.b - a.b) * blend, a.a + (b.a - a.a) * blend);
    }

    // Keep the overlay in step with the photograph when changing treatments.
    function shade(color) {
        const base = scenePhotos.treatedColor(color, current.treatment);
        return !blend || current.treatment === incoming.treatment ? base
            : mix(base, scenePhotos.treatedColor(color, incoming.treatment));
    }

    function select(key) {
        // Both photos are still resident. Reverse from this frame without
        // dropping the less visible photo or requesting another decode.
        if (fade.running && !synchronous) {
            if (key === current.key && treatment === current.treatment) {
                queuedScene = "";
                animateTo(0);
                return;
            }
            if (key === incoming.key && treatment === incoming.treatment) {
                queuedScene = "";
                animateTo(1);
                return;
            }
            // Dropping either photo in the middle of a fade produces a flash.
            // Ease to the nearer endpoint, then load only the latest request.
            const draining = !!queuedScene;
            queuedScene = key;
            if (!draining)
                animateTo(progress < 0.5 ? 0 : 1, 160);
            return;
        }
        queuedScene = "";
        // Cancels any pending Qt image request before the slot is reused.
        fade.stop();
        if (blend >= 0.5)
            current = incoming;
        progress = 0;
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
            animateTo(1);
        else
            finish();
    }

    function animateTo(end, duration = 280) {
        fade.stop();
        fade.from = progress;
        fade.to = end;
        fade.duration = Math.max(1, Math.round(duration * Math.abs(end - progress)));
        fade.start();
    }

    function finish(end = 1) {
        if (end)
            current = incoming;
        progress = 0;
        incoming.clear();
        if (queuedScene)
            select(queuedScene);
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
        finish(fade.to);
    }
    NumberAnimation {
        id: fade
        target: deck
        property: "progress"
        onFinished: deck.finish(to)
    }

    component Layer: Item {
        id: slot
        property string key: "neutral"
        property string treatment: scenePhotos.treatments[0].id
        readonly property string resource: key + "/" + treatment
        readonly property var spec: Catalog.get(key)
        readonly property rect frame: Catalog.crop(spec, deck.width, deck.height, deck.compact)
        property alias photo: image
        property var sample: deck.emptySample
        // Score labels cross the brightest part of city and stadium photos.
        readonly property color overlayTint: spec.tint === "city"
            ? (deck.cityFallback === "neutral" ? "#11031725" : "#4c031725")
            : spec.tint === "basketball" ? "#69001523" : "#29001523"
        readonly property color cardTint: spec.tint === "arena" ? "#cc1d405e"
            : spec.tint === "fenway" ? "#b41e3541" : "#b51d324b"
        readonly property color playerTint: spec.tint === "arena" ? "#be103859" : "#bf132d40"
        anchors.fill: parent
        z: deck.current === slot ? 0 : 1
        opacity: deck.current === slot ? 1 : deck.blend

        function clear() {
            image.source = "";
            key = "neutral";
            sample = deck.emptySample;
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
