# A Sports App

Follow games across eight leagues and listen to 121 radio stations in one
desktop app. Pair a broadcast with a game, rewind without seeing the score
and record your team's next game. The compact player keeps the radio
within reach while you work.

[Screenshots](#screenshots) · [Try it](#try-it) · [Game day](#listen-alongside-a-game) · [Radio](#radio) · [Recording](#record-and-replay) · [User guide](USER_GUIDE.md) · [Build and test](DEVELOPMENT.md)

[![Following with Aston Villa at Chelsea over the London skyline and a schedule of favorite teams](media/following.png)](media/following.png)

**Development builds only.** Build from source to try the app. CI tests
packages without publishing them. [Team and station artwork](assets/README.md)
is excluded from the code license.

## Screenshots

These screenshots use sample games and broadcasts. Select one to see it full size.

| Choose your teams | Record one station while listening to another |
| :--- | :--- |
| [![First visit with options to choose teams, find a station or browse scores](media/welcome.png)](media/welcome.png) | [![Library recording a Boston show while WEEI plays in the dock](media/library.png)](media/library.png) |

| Follow a game without spoilers | Listen to the broadcast |
| :--- | :--- |
| [![Red Sox and Yankees at Fenway Park with the score hidden while WEEI is paused](media/score-protection.png)](media/score-protection.png) | [![WEEI 93.7 in Boston with the rewind buffer, station list and recording indicator](media/radio.png)](media/radio.png) |
| **See each play** | **Record your team** |
| [![Maple Leafs and Bruins play-by-play with a home radio option](media/game-day.png)](media/game-day.png) | [![Bruins recording rule with an early start and automatic overtime](media/record-by-team.png)](media/record-by-team.png) |

| Explore a city | Check a station’s coverage |
| :--- | :--- |
| [![KiSS West Coast 104.9 on Radio against Vancouver’s waterfront and mountains](media/vancouver.png)](media/vancouver.png) | [![WEEI station details with today’s matchup, usual team, regional limits and a stream check](media/station-info.png)](media/station-info.png) |

**Compact radio** keeps listening controls close while you work. Press **Ctrl+E**
to switch views. Make the window shorter for the smaller layout.

| Full controls and presets | Live radio in a shorter window |
| :--- | :--- |
| [![98.5 The Sports Hub playing live in the tall player with replay, presets and sleep controls](media/compact.png)](media/compact.png) | [![Compact live radio with the Boston skyline and 30-second replay controls](media/mini.png)](media/mini.png) |

<a id="build"></a>

## Try it

On Linux, start with a C++20 compiler, CMake 3.21+, Qt 6.5+, Go 1.24+, a C
compiler and Make. Check the [required Qt modules and build tools](DEVELOPMENT.md#build)
first. The initial build downloads Go modules, Opus and libopusenc.
From the repository root, run

```sh
bin/build
./build/a-sports-app --mode live
```

<a id="offline-modes"></a>

Live mode checks scores on startup. Run `./build/a-sports-app` without
arguments for an offline preview, or add `--mode sample` to try playback
with *Ballpark*, a 64-second instrumental loop. The [build guide](DEVELOPMENT.md#build)
also covers a Qt-only demo, offline builds and Windows and macOS toolchains.

In live mode, **Settings → App updates** shows the installed version.
Default builds have no trusted release key and make no update requests.
See [how updates work](USER_GUIDE.md#app-updates) for signed builds and rollback.

<a id="team-pages"></a>
<a id="personalization"></a>

## Scores and standings

New profiles start without favorite teams. Choose teams and leagues,
find a station or browse scores. Use the heart in the toolbar to change
your picks at any time. In **Teams**, use **Ctrl+Up** or **Ctrl+Down** on a favorite to
move it in the list. NHL and MLB start enabled.
You can add the NBA, NFL, NCAA football, NCAA men's basketball, Premier
League and MLS.

Choose **Scores → Grid** to see several games at once. Pin matchups across
leagues, then choose **Pinned** to narrow the board. Open a card for Game day,
listen to an available broadcast or resume a recording with the score hidden.

Select the **Watch** star to add a game to **Following**. Click a matchup to
feature it or **Auto-select** to let the app choose. Open **Game day**
for play-by-play, scoring, team stats and box scores when available.
Stay at the top to follow the game live, or scroll back to read a play
while new ones arrive. Select a team to see its recent results and next game.
Check **Following → Daily agenda → 7 days** for upcoming games, broadcasts
and recording plans. **Standings** covers the six non-college leagues.

Press **Ctrl+N** for a new scores window or **Ctrl+Shift+N** to show
**Following** alongside the compact player. You can keep a team in view
while browsing another date in the main window.

[Schedules and team pages](USER_GUIDE.md#scores-and-standings) · [Personalization](USER_GUIDE.md#personalization)

## Listen alongside a game

Click **Listen** or the headphones on a Following or Scores row, or press
**Shift+Enter** on the matchup. If you’re already listening, **Radio** returns
to your player with the rewind buffer intact.

Find live matchups in **Radio → On air now**, or turn on **Has radio** in Scores
to see games with a matching station. Pin games in Scores and use
**Ctrl+Shift+P** to switch broadcasts from the full or compact player.

Choose **Listen** on a matchup to pair its broadcast with the game. If
there are several feeds, compare the home and away stations and their
regional limits. If there's no match, use **Details → Game radio settings**
to choose a station yourself. Online programming can differ from the local
broadcast.
Open **Details** to see whether a match comes from a game listing or a
team’s usual station. Select **Wrong broadcast?** to flag a feed for one
game on this device.

**Pause or rewind a paired broadcast and the score stays hidden** until
you choose **Reveal score**, even after you go live. To hide results before
you pick a game, turn on **Settings → Hide all scores**. If the radio is
ahead of your TV, use **Audio output → Output & delay** to add up to
30 seconds of delay.

[Broadcast listings and spoiler protection](USER_GUIDE.md#listen-alongside-a-game)

<a id="compact-player"></a>
<a id="presets-and-recent-stations"></a>
<a id="finding-stations"></a>

## Radio

Press **Ctrl+K** and search by station, city, team name or abbreviation.
Open **Details** beside a station to see its usual teams, today’s available
games and regional restrictions.
**Check stream** tests for audio without starting playback. A successful
check can’t confirm which game is on the stream.

In **Radio**, press **Play** to hear the selected station, initially WEEI 93.7.
Hover over the waveform to preview the delay, then drag and release to seek.
Use `[` and `]` to skip 30 seconds or choose **Go live** to catch up.
**Ctrl+E** switches to the compact player without losing your place.
Changing games keeps the station playing. If a stream drops, press **R**
in the player to retry without losing buffered audio. Stopping or
retuning clears your rewind history.

<a id="station-health"></a>
<a id="diagnostics"></a>

Click the **headphones** to choose a speaker. Live mode supports
[Google Cast, Sonos and optional AirPlay](USER_GUIDE.md#network-speakers).
Use a trusted network. Cast and Sonos stream unencrypted audio locally.

[Presets and compact controls](USER_GUIDE.md#radio) · [Station health](USER_GUIDE.md#station-health) · [Diagnostics](USER_GUIDE.md#diagnostics)

## Record and replay

Press **Record** in Radio to capture one station while listening to
another. From a matchup, choose **Record game** to review the station,
start time and padding. Open **Library → Schedules** for team rules or
weekly shows. [Week ahead](USER_GUIDE.md#week-ahead) shows overlaps and
estimated space. Skip a single airing without pausing the weekly rule.
If a game moves, review its new time or station before changing a booking.

[Catch up on a game](USER_GUIDE.md#catch-up-on-a-game) from **Game day**
or **Details**, even while it's recording. Team rules look seven days
ahead. In **Recording settings**, you can hide scores for new team
bookings, turn on in-app alerts or [review older played shows](USER_GUIDE.md#review-recording-cleanup).

The Library shows the last saved show, next capture, recent problems
and storage use. Choose **Listen from beginning** while a recording is in progress. Press **B**
to bookmark what you're hearing, even while the recorder is running.
Open **Game day → Moments** to revisit bookmarks, timed scoring plays
and game chapters on a saved broadcast. Adjust the radio delay if the call
comes later. [Replay and clips](USER_GUIDE.md#game-moments) stay on your computer.

<a id="unattended-recording"></a>
<a id="back-up-the-recording-library"></a>

Keep the computer awake and the app running for scheduled recordings.
On Linux, the optional [login recorder](USER_GUIDE.md#unattended-recording)
can run saved bookings after you quit. Keep the app open to discover
new team games and follow overtime.

[Recording and replay guide](USER_GUIDE.md#record-and-replay) · [Library backups](USER_GUIDE.md#back-up-the-recording-library)

## Desktop and alerts

The app keeps up to eight local [profile backups](USER_GUIDE.md#profile-backups).
Preview changes before restoring favorites, custom stations or settings.
Recordings have a separate [library backup](USER_GUIDE.md#back-up-the-recording-library).

Open **Settings** and [search](USER_GUIDE.md#find-a-setting) for **ticker**,
**tray** or **reminders**. Choose **Settings → Personalization → Window at launch → Tray**
for [widget-first startup](USER_GUIDE.md#widget-first-startup). The tray menu has
playback controls, station selection and followed scores. Omarchy users can add the
[scores popup](integrations/omarchy-scores/README.md) and
[radio player](integrations/omarchy/README.md) independently. Both use
the same live session as the app.

<a id="explore"></a>

[Desktop settings](USER_GUIDE.md#desktop-and-alerts) · [Keyboard shortcuts](USER_GUIDE.md#explore)

<a id="command-line-review"></a>

## Import from Sportray and Yakker

Both apps are optional. Use **Settings → Import from Sportray & Yakker**
in live mode to review and copy favorites, settings and recordings into a
new profile. Alerts start off and schedules start paused. Disable duplicate
jobs in the old apps before enabling them here.

[Import, verify and roll back](USER_GUIDE.md#import-from-sportray-and-yakker) · [Command-line review](USER_GUIDE.md#command-line-review)

<a id="test-playback-and-rendering"></a>
<a id="where-to-make-changes"></a>

## Build and test

Run `bin/test` to build and test with local score fixtures and silent audio.
The Qt Quick and C++20 interface shares one [score service](scores/README.md)
adapted from Sportray and one [Go audio helper](audio/README.md) based on Yakker.

<a id="install-a-linux-build-for-your-account"></a>
<a id="check-an-installed-build"></a>
<a id="make-a-linux-test-archive"></a>

[Playback and rendering tests](DEVELOPMENT.md#test-playback-and-rendering) · [Source layout](DEVELOPMENT.md#where-to-make-changes) · [Linux installation](DEVELOPMENT.md#install-a-linux-build-for-your-account) · [Packaging and upgrade checks](DEVELOPMENT.md#check-an-installed-build)

## Licensing

The code is [MIT licensed](LICENSE). Team and station marks belong to their
owners. A Sports App is unaffiliated with the teams, leagues and broadcasters.
Review [artwork rights](assets/README.md), third-party licenses and provider
permissions before redistributing.
