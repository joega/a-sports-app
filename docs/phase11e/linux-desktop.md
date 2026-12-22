# Linux desktop qualification

Three consecutive runs passed on Linux x86-64 on December 21, 2026 with the extracted private AppImage and Qt 6.12.1. The app SHA-256 was `a0147c386ef9308d79ee7f1d65278e5378096241e44e1ea73648b17056281f12`. The helper SHA-256 was `ebbf184fcbbfbe49f0b675bd2f5f1d5cd84bb0dff2d62c6bfe94b7aa724cf5e6`.

## Repeat from the checkout root

Use Python 3 with dbus-python and PyGObject (GLib), dbus-daemon, a C++17 compiler available as `c++`, pkg-config and a matching Qt development kit with Gui, Qml and moc. The host must allow private Unix sockets and a loopback HTTP listener. Adjust the kit and extracted paths for another build. Omit the export if system pkg-config already selects the matching Qt kit.

```sh
export PKG_CONFIG_PATH="$PWD/build/11e/sdk/6.12.1/gcc_64/lib/pkgconfig"
app=build/11e4/recheck/squashfs-root/usr/bin/a-sports-app
sha256sum "$app" "$(dirname "$app")/a-sports-audio"
python3 -B tests/native_desktop_linux.py "$app"
```

The [runner](../../tests/native_desktop_linux.py) starts a private bus with [no service activation directories](../../tests/desktop-bus.conf). Each run creates a disposable home, runtime directory and live profile with no leagues enabled. Both launches use offscreen Qt, software rendering and silent output. The app receives no host session or system bus address, display or audio server. The runner checks that the MPRIS owner PID matches the child before sending commands.

## MPRIS

The first launch uses the extracted executable and helper without test plugins. Two loopback station URLs serve the bundled MP3. The player started stopped with empty metadata, accepted a volume change and advanced its cursor after Play. Pause and PlayPause changed the advertised state. Next and Previous requested the expected streams, and switching stations changed the track ID. The initial metadata contained only the station title and track ID. Stop cleared metadata and Quit exited cleanly.

Raise returned successfully. The expected offscreen warning `This plugin does not support raise()` leaves compositor focus and stacking unverified.

## Notification routing and fallback

The second launch alone loads a [Qt test plugin](../../tests/native_desktop_fixture.cpp) compiled in the temporary directory. It disables polling before enabling NHL fixtures, opens tomorrow’s slate on the radio page and feeds a live score change through the packaged score model. The test plugin observes window state. The app handles delivery and routing.

A simulated freedesktop notification service received TOR 1 – 3 BOS and emitted the supplied Open game action for its receipt. The app returned to the live day and opened the expected game on Following with the updated score. After the service released its name, the next change produced an in-app TOR 1 – 4 BOS banner for the same game and live day with no tray available. The app again quit cleanly.

This covers the actual D-Bus exchange with a simulated daemon. A visible shell notification, physical media keys, tray menu interaction, compositor activation and desktop-specific notification policies still need a graphical session.
