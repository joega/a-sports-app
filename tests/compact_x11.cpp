// Exercise Qt's XCB shortcut handling. A headless Wayland virtual keyboard
// does not necessarily deliver its modifiers to rootless Xwayland clients.
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <cstdlib>

int main(int argc, char **argv) {
    if (argc != 2)
        return 1;
    const Window expected = std::strtoul(argv[1], nullptr, 10);
    Display *display = XOpenDisplay(nullptr);
    if (!display)
        return 1;
    Window focused = None;
    int revert = 0;
    XGetInputFocus(display, &focused, &revert);
    if (focused != expected || focused == None || focused == PointerRoot)
        return 1;
    XEvent event{};
    event.xkey.display = display;
    event.xkey.root = DefaultRootWindow(display);
    event.xkey.window = expected;
    event.xkey.same_screen = True;
    event.xkey.state = ControlMask;
    event.xkey.keycode = XKeysymToKeycode(display, XK_e);
    event.type = KeyPress;
    if (!event.xkey.keycode || !XSendEvent(display, expected, False, KeyPressMask, &event))
        return 1;
    event.type = KeyRelease;
    const bool sent = XSendEvent(display, expected, False, KeyReleaseMask, &event);
    XCloseDisplay(display);
    return sent ? 0 : 1;
}
