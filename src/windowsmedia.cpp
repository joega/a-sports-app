#include "desktop.h"
#include "mediakeys.h"
#include <QAbstractNativeEventFilter>
#include <QApplication>
#include <qt_windows.h>

namespace {
class WindowsMedia final : public QObject, public QAbstractNativeEventFilter {
  public:
    explicit WindowsMedia(Desktop *owner) : QObject(owner), desktop(owner) {
        qApp->installNativeEventFilter(this);
        connect(owner, &Desktop::nativePlaybackChanged, this, [this](const QString &title) {
            update(!title.isEmpty());
        });
    }

    ~WindowsMedia() override {
        qApp->removeNativeEventFilter(this);
        update(false);
    }

    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *result) override {
        const auto *msg = static_cast<const MSG *>(message);
        const char *action = nullptr;
        if (type == "windows_dispatcher_MSG" && msg->message == WM_HOTKEY && !msg->hwnd)
            action = keys.hotkey(msg->wParam, HIWORD(msg->lParam));
        else if (type == "windows_generic_MSG" && msg->message == WM_APPCOMMAND)
            action = WindowsMediaKeys::appCommand(HIWORD(msg->lParam));
        if (!action)
            return false;
        if (result)
            *result = TRUE;
        desktop->mediaCommand(QString::fromLatin1(action), msg->message == WM_HOTKEY);
        return true;
    }

  private:
    void update(bool active) {
        // Qt already pumps this thread's dispatcher queue, including while
        // the main window is hidden. Never reserve a volume key.
        keys.update(active, [](int id, unsigned key) {
            return RegisterHotKey(nullptr, id, MOD_NOREPEAT, key) != FALSE;
        }, [](int id) { UnregisterHotKey(nullptr, id); });
    }

    Desktop *desktop;
    WindowsMediaKeys keys;
};
}

void attachNativeMedia(Desktop *desktop) {
    if (QGuiApplication::platformName() == "windows")
        new WindowsMedia(desktop);
}
