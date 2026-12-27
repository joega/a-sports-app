# Omarchy scores

Check a game, follow a team or start a listed broadcast from the bar. The
scores popup runs independently of the [radio popup](../omarchy/README.md).
Both use the same running Linux session of A Sports App. The app owns live
requests, cache, watches, alerts and playback. Keep it running in live mode
for updates. If you use the tray, **Always use tray** keeps the session
alive between games.

## From the bar

The sport icon follows today's games. An urgent dot marks live favorites.
An accent dot marks an upcoming favorite. Hover for the score, live count
or next start. Opening another day leaves the bar on today.

- **Scores** opens on Following. Choose a badge to focus a team, or use
  the league menu to see a wider slate. Filters apply before paging. Each
  page holds up to 96 games. The selected team leads its score. The bell
  watches one game. The star follows a team. Undo is available briefly
  after a watch or favorite change.
- **Game details** keeps the same team order. Periods, stats, notes and
  broadcasts depend on provider coverage. **Listen** uses the app's
  station matching and can open a choice of feeds. Broadcast rights vary.
  Choose **Full details** for the complete app view.
- **Calendar** browses individual dates independently of the desktop
  scoreboard. **Team calendar**, also available from the calendar icon
  next to favorites, shows upcoming games and recent results in 35-day
  windows. Select a team name in standings or details to open its schedule.
  Opening a schedule reads cached games. **Load schedules** requests up
  to eight eligible teams from the current selection. Pick one team to
  look beyond the first eight. Each view lists up to 128 games. A game
  opens its league and day, and **Open in app** opens the team schedule or
  calendar. Finish an open desktop calendar before requesting another batch.
- **Standings** uses the supported enabled leagues. Team stars update
  the same favorites as the app. Protected leagues hide their tables.
- **Settings** includes searchable favorites, ordering, separate league
  enable and follow switches, game alerts, score protection and ticker
  controls. Open the app for quiet hours, reminder times and team-specific
  overrides. A watch follows the app's notification preferences. Avoid
  enabling alerts in both Sportray and A Sports App during a transition.

Score protection masks the bar, score rows and result details. **Reveal here**
temporarily shows one globally hidden game in the open detail view. Leaving
the game or closing the popup ends the reveal. Individually protected games
must be revealed in the app.

| Key with popup focus | Action |
| --- | --- |
| [ / ] | Previous or next day |
| T / G / S | Today, calendar or standings |
| A | Team calendar |
| F | Cycle All, Live and Favorites |
| ↑ / ↓ then Enter | Select and open a game |
| R | Refresh the current view |
| Ctrl+Z | Undo the latest supported popup edit |
| Escape | Go back or dismiss |

## Install manually

Use an Omarchy desktop with Quickshell and a matching Linux build with
Qt D-Bus and the audio helper. From the repository root, for a fresh
install, run

```sh
id=io.github.joega.asportsappscores
dest="$HOME/.config/omarchy/plugins/$id"
omarchy plugin validate integrations/omarchy-scores &&
  mkdir -p "$dest" &&
  cp -R integrations/omarchy-scores/{manifest.json,LICENSE,*.qml,*.js,i18n} "$dest/" &&
  omarchy plugin enable "$id" --section right
```

Use `a-sports-app --mode live --widget-first` for a quiet login. **Start
A Sports App** keeps the popup open and uses the same flag through the
launcher on the shell's PATH. Install the matching app first.
Older builds without the scores connection
cannot supply the popup. Disable it with
`omarchy plugin disable io.github.joega.asportsappscores`.

## Connection and privacy

The widget looks for `org.mpris.MediaPlayer2.ASportsApp` and connects to
`$XDG_RUNTIME_DIR/a-sports-scores-v1`. Other processes under the same user
can access the score data and controls, including profile edits and the
Listen action. A closed popup receives just the bar summary. The open
popup gets selected scores and preferences. Team search requests the
directory only while the picker is open. The app supplies small PNG
badges from local assets. The widget does not read profile files or
contact score or artwork providers directly.

The favorite ranking and icon vocabulary come from
[Sportray](https://github.com/joega/sportray). See the
[license](../../scores/Sportray-LICENSE.txt).

## Verify without installing

```sh
omarchy plugin validate integrations/omarchy-scores
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input integrations/omarchy-scores/tests
python3 -B tests/omarchy_desktop.py build/a-sports-app
```

The last check uses the [private desktop harness](../../tests/endurance_desktop.py)
and requires a built app with its matching audio helper.
