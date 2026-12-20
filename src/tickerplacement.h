#pragma once

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QWindow>
#include <wayland-client.h>

// Adapted from Sportray's TickerPlacement. Only the ticker gets a layer
// surface. The main window always uses Qt's normal shell.
class TickerPlacement final : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE bool place(QWindow *window, bool top)
    {
        static const bool supported = supportsLayerShell();
        if (!window || !supported)
            return false;
        using Layer = LayerShellQt::Window;
        auto *surface = Layer::get(window);
        surface->setScope(QStringLiteral("a-sports-app-ticker"));
        surface->setLayer(Layer::LayerTop);
        surface->setKeyboardInteractivity(Layer::KeyboardInteractivityOnDemand);
        surface->setActivateOnShow(false);
        if (!window->isVisible()) {
            surface->setExclusiveZone(window->height());
            connect(window, &QWindow::heightChanged, surface, &Layer::setExclusiveZone);
        }
        surface->setMargins(QMargins(0, 8, 0, 8));
        surface->setAnchors(top ? Layer::AnchorTop : Layer::AnchorBottom);
        return true;
    }

private:
    static bool supportsLayerShell()
    {
#if QT_CONFIG(wayland)
        auto *native = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
        if (!native)
            return false;
        bool supported = false;
        static const wl_registry_listener listener{
            [](void *data, wl_registry *, uint32_t, const char *name, uint32_t version) {
                if (version >= 4 && qstrcmp(name, "zwlr_layer_shell_v1") == 0)
                    *static_cast<bool *>(data) = true;
            },
            [](void *, wl_registry *, uint32_t) {}
        };
        auto *registry = wl_display_get_registry(native->display());
        wl_registry_add_listener(registry, &listener, &supported);
        wl_display_roundtrip(native->display());
        wl_registry_destroy(registry);
        return supported;
#else
        return false;
#endif
    }
};
