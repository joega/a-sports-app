# Linux window qualification

On December 21, 2026, the Linux x86-64 executable extracted from the private AppImage passed [the window check](../../tests/linux_windowing.py) under Sway 1.12. Its SHA-256 was `a0147c386ef9308d79ee7f1d65278e5378096241e44e1ea73648b17056281f12`. Qt Quick used its default OpenGL backend with Mesa 26.3.1 llvmpipe, OpenGL 4.6. Sway used Pixman on one headless 1366 × 920 output.

## Repeat from the checkout root

Use Python 3, Sway with Xwayland, Mesa software rendering, D-Bus, gdbus, grim and wtype. Run as a regular user with permission to create local sockets. Keep the scratch path short enough for Unix socket names.

```sh
mkdir -p build/11e5/windowing
app=build/11e4/recheck/squashfs-root/usr/bin/a-sports-app
sha256sum "$app"
TMPDIR="$PWD/build/11e5/windowing" python3 -B tests/linux_windowing.py "$app"
```

The test creates a temporary home, XDG directories and session bus. A private Sway configuration exports its own display addresses into that directory. The test verifies the compositor socket, headless output, focused window PID and shell before driving the app. The live profile has no enabled leagues, alerts off and background mode on. Audio uses the silent test device. No desktop settings or existing profiles are required.

## Results and limits

- Both Qt Wayland and Qt XCB on Xwayland opened tiled, then floated at the requested 960-pixel outer width. Both displayed a 480 × 320 compact client area. Each checked state had at least 64 distinct sampled colors in a 380 × 220 interior region. These in-memory samples detect blank windows without evaluating typography or layout quality.
- On Wayland, Ctrl+E switched to compact and back. The restored client was 962 × 725 after starting at 956 × 692. The test accepts a return to full view with some size drift. Exact geometry restoration remains unverified.
- On Xwayland, synthetic Ctrl+E did not produce the expected compact geometry. A separate `--view compact` launch verified compact rendering. Keyboard switching on Xwayland remains open.
- With no tray watcher, all three windows exited successfully on compositor close despite `background=true`. Each launch held the profile lock and the DVR file lock. Each exit removed the profile lock and released the advisory lock on the persistent DVR file.
- The headless session logged unavailable portal and wallpaper services, Wayland keyboard focus warnings, Xwayland software rendering and teardown warnings. These runs do not exercise a real tray, a physical GPU, a standalone Xorg session, desktop portals or a multi-monitor setup.
