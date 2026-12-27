# Omarchy radio popup

Open the player from the bar while A Sports App is running in live mode.
The popup, mini player and full Radio screen share one session. Dismissing
the popup leaves playback and recording alone.

| Gesture | Action |
| --- | --- |
| Click | Open or close the player |
| Right-click | Search stations, with favorites first |
| Middle-click | Play or pause |
| Scroll up or down | Adjust app volume by five percentage points |
| Ctrl+scroll up or down | Previous or next station in directory order |
| Ctrl+F in the player | Search by station, city or call sign |
| Escape | Return to Listen or dismiss the popup |

**Listen** shows the selected station, favorite heart, status and volume.
Choose a station while stopped to queue it for Play. While listening, a
selection switches the stream. Use the speaker button or right-click the
volume slider to mute and restore the previous level. The desktop icon
shows the app. The small window icon opens the mini player.

With **Live only**, Pause starts temporary replay. When audio is available,
use the timeline, 30-second buttons or **Go live**. **Sleep** stops playback
after 15, 30, 45 or 60 minutes. Choose **Off** to clear it.

**Record** offers 15, 30, 60 or 180 minutes. **Stop** ends listening.
To finish a capture, select **Recording** and confirm **Stop recording**.
If several recordings share the station, select the right one in Library.
The dot on the station badge indicates recording activity, including on
other stations.

**Library** plays recordings and clips. Saved playback includes speed
controls and bookmarks where supported. **Schedules** shows upcoming
times in the local time zone. Select a rule or **Add schedule** to open
the app's editor. The popup shows up to 50 entries per section. Choose
**Manage in app** for the complete lists and editing tools.

## Install manually

Use an Omarchy desktop with Quickshell and a Linux build of A Sports App
with Qt D-Bus and the audio helper. From the repository root, for a fresh
install, run

```sh
id=io.github.joega.asportsapp
dest="$HOME/.config/omarchy/plugins/$id"
omarchy plugin validate integrations/omarchy &&
  mkdir -p "$dest" &&
  cp -R integrations/omarchy/{manifest.json,LICENSE,*.qml,*.js,i18n} "$dest/" &&
  omarchy plugin enable "$id" --section right
```

Use `a-sports-app --mode live --widget-first` in a login entry for a
quiet start. **Start A Sports App** in the disconnected popup uses the
same flag and keeps the panel open. Install the matching app first and
keep its launcher on the shell's PATH. The monitor button opens the full app.
To keep listening after closing the window, choose **Keep if busy** or
**Always use tray** on a desktop with a system tray. Disable the widget
with `omarchy plugin disable io.github.joega.asportsapp`.

## Connection and privacy

The widget targets only `org.mpris.MediaPlayer2.ASportsApp`. When live mode
owns that media session, matching Linux builds also provide a user-only
socket at `$XDG_RUNTIME_DIR/a-sports-radio-v1`. Other processes running
as the same user can access the controls and request the same data. Keep
that in mind on shared accounts. The bar receives station identity, local
artwork, playback state and recording activity. Opening the popup subscribes
to the directory, favorites, replay timing, sleep state and a limited
Library and schedule view using the app's spoiler-aware titles. No stream
URLs, recording paths or profile files are needed by the widget.

The widget has no polling service or independent audio engine. It only
launches the app when you explicitly choose **Start A Sports App**.
Demo and sample modes do not advertise a player. With an older live build,
the basic player uses MPRIS alone. Right-click plays or pauses and
middle-click advances to the next station in that mode. Quickshell may
log a missing socket when connecting to an older build.

The shell controls and transport icons adapt Yakker's MIT-licensed
FocusButton, FocusIcon and FocusSlider at d1449db. See [LICENSE](LICENSE).

## Verify without installing

Run the widget checks from the repository root. The second command uses
the private Sway desktop and loopback fixture from
[the desktop endurance test](../../tests/endurance_desktop.py). Supply the
built executable beside its matching audio helper.

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input integrations/omarchy/tests
python3 -B tests/omarchy_desktop.py build/a-sports-app
```
