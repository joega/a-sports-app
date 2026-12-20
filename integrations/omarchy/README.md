# Optional Omarchy bar widget

Start A Sports App with `--mode live`. Click the headphones to show the
window, right-click to play or pause, and hover for the station name. The
icon takes the theme accent while playing and dims when disconnected.

The widget only observes and controls `org.mpris.MediaPlayer2.ASportsApp`
on the session bus. It never starts the app, requests scores, opens streams
or controls other players. Demo and sample modes leave it disconnected.
The standalone build does not install or require the widget.

## Install manually

From the repository root on an Omarchy system with Quickshell, run these
commands for a fresh install.

```sh
id=io.github.joega.asportsapp
dest="$HOME/.config/omarchy/plugins/$id"
omarchy plugin validate integrations/omarchy &&
  mkdir -p "$dest" &&
  cp -R integrations/omarchy/{manifest.json,BarWidget.qml,Station.js,i18n} "$dest/" &&
  omarchy plugin enable "$id" --section right
```

Disable it with `omarchy plugin disable io.github.joega.asportsapp`.

To check station text handling without installing the plugin, run
`QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input integrations/omarchy/tests`.
