# A Sports App

A Qt Quick and C++20 dashboard for eight leagues and 51 radio stations,
including WEEI 93.7 and 98.5 The Sports Hub. One [score service](scores/README.md)
adapted from Sportray supplies the main window, ticker and alerts.
One [audio helper](audio/README.md) keeps Yakker’s rewind history across all
views. Neither original app needs to be installed.

**Development builds.** Public CI tests packages without publishing them.
The code license excludes [team and station artwork](assets/README.md).
Check third-party licenses, artwork rights and provider permissions before redistributing.

## Try it

```sh
bin/build
./build/a-sports-app --mode live
```

Live mode checks scores on startup. The Bruins and Red Sox are the initial
favorites. Open **Teams** to reorder them, pick other teams, follow a whole
league or turn a league off. Browse dates with the arrows and click the
date to return to today. **Watch** adds an individual game to Following.
Click a matchup to feature it, then **Auto-select** to resume automatic
selection. Following gives the full list area to games. Find favorite stations
in **Radio**. The player docks below the other tabs when you start listening
or recording. It stays visible during pauses and reconnection. When only a
recording is active, click its status to open **Library**.

In **Radio**, press **Play** for the selected station, initially WEEI. While stopped, choosing
a station queues it for Play. During playback, choosing one retunes immediately.
Switch tabs or press **Ctrl+E** for compact mode. Pause, skip
30 seconds, drag the waveform or click the delay to return to live.
Pause holds your place until it ages out of the selected history window.
Stop and retuning clear that history. Changing games leaves the radio alone.
When you pair a game, the player shows its team abbreviations next to the
playback status, even while you browse another league. Click the station
artwork to return to Radio.
Online programming depends on the broadcaster and can differ from the
local game broadcast.

Click the **headphones** to choose **Audio output**. Look beside volume in
the full player or bottom bar, or at the top of the compact window. Connect
Bluetooth speakers in system settings first, then click **Refresh**. The picker lists outputs
available to this computer. Choosing one affects only this app. Use
**System default** to follow the desktop again. The choice lasts until the
audio helper exits. Switching can briefly interrupt sound while the device
opens. The station, rewind history, saved playback position and recording
jobs stay in place. If the new device fails to open during playback, the
player tries the previous output. After a disconnection the OS may move
sound to another speaker. Refresh the list to check availability.

**Remember a speaker.** In live mode, select an output, then open
**Audio output → Output & delay → Remember**. Save up to 12 shortcuts. Each
launch starts on **System default**. Choose **Reconnect** to look for
that exact device again. If a Sonos group's rooms have changed, find
the new group and check who will hear it before selecting it.
**Forget** removes the shortcut without stopping the current stream.

**Match radio to TV.** If the announcer is ahead of the picture, open
**Audio output → Output & delay** and add a second at a time. Fine-tune with
the 0.1 s buttons, up to 30 s. **Go live** keeps this delay. **Reset**
removes it. System default and remembered outputs keep separate settings
across launches. Other outputs keep theirs for this session. A linked
game's score stays hidden until you reveal it. The delay affects live
radio only. It cannot speed up a broadcast that is already behind the TV.

**Google Cast in live mode.** Open the headphones beside volume and click
**Find Cast**. This looks for receivers on the same private IPv4 network.
Pick a speaker or TV marked with the Cast icon. During playback this can replace another session on that
device. If the player is stopped, casting begins on Play. Open the Cast
icon beside volume and choose **System default** to bring playback back.

**Sonos in live mode.** Open **Audio output → Find Sonos**. Check room
volume in Sonos first. Pick a room or existing group. A paired soundbar
and subwoofer share a row. Every room in a group will hear the stream.
Choosing it during playback replaces the current source, and choosing it
while stopped takes effect on Play. The app leaves room volume and grouping
alone. If you regroup speakers, click **Find Sonos** again and reselect.
Choose **System default** to return to the computer.

**AirPlay in live mode.** With the [optional sender](audio/README.md#airplay)
installed, open **Audio output → Find AirPlay**. Discovery alone never
starts playback or pairing. Check the receiver volume first. Select a
receiver and, if prompted, enter the four-digit code from its screen in
the app. You can do this with playback stopped. Press **Play** when ready.
Switch back through **Audio output → System default**. Fixed passwords
and Apple Home-only access are unsupported. Compatibility varies by
receiver and firmware.

AirPlay pairings normally last until the audio helper exits. **Remember**
also tries to save a verified pairing in your operating system’s keyring.
The app never saves the four-digit code. A receiver may still ask for a
new code. If secure storage is unavailable, you can keep the shortcut and
pair again. **Forget** can delete the saved pairing while the TV is offline.
If deletion fails, unlock the keyring and try **Forget** again. Profiles
under the same OS account share the keyring entry for a receiver. Moving
a profile to another computer copies the shortcut and delay only.

**For all network outputs**, keep the app running and the computer awake.
The computer streams the player's audio, including saved recordings, to
the receiver. Use the app to pause, rewind and adjust volume. Receiver
buffering can delay those changes by several seconds. Use a trusted home
network. AirPlay sends audio directly to the receiver. Older receivers
may accept unencrypted audio.

**Cast and Sonos** use an unencrypted local audio stream.
If discovery works but playback fails, check local network and
firewall permissions for the audio helper. The receiver connects back to
the computer on **TCP 24783**. Restrict any firewall exception to the
chosen receiver or group coordinator on your private network. No router
port forwarding is needed. Guest networks can block traffic between devices.
See the [Cast](audio/README.md#google-cast) and [Sonos](audio/README.md#sonos)
notes for setup and test details.

Open **Settings → Background** to compare treatments
on the current scene. **Soft dusk** is the default. Choose **Original** for the
full sunset colors, or try **Dimmed**, **Warm sepia**, **Blue hour** or **Black & white**.
Click a treatment or use the left and right arrow keys to switch immediately.
Live and sample profiles remember the choice across restarts. It also applies
to compact mode and detached score windows. Logos and controls keep their colors.

The Linux desktop entry starts live mode. A direct launch without arguments
opens the offline preview. The original live profile stores preferences in `live/profile.json`
under Qt’s application configuration directory. Sample mode uses a separate
`profile.json`. Each profile supports one writer. Captures, diagnostics and
demo sessions leave both profiles alone. Legacy data is imported only on request.

## Import from Sportray and Yakker

1. In live mode open **Settings → Import from Sportray & Yakker**.
   The preview lists each desktop and widget source
   separately, alongside the active A Sports App profile. Check the counts,
   conflicts, missing audio and free space. Use **Review all** to expand a long
   list of conflicts and warnings. Preview leaves the sources alone.
2. Choose **Desktop**, **Widget** or **This app** separately for scores and
   radio. The preferred source wins conflicts and supplies the first favorites.
   Unique favorites from the other sources follow in order. Review warnings
   about expired watches, invalid settings or unmatched team overrides.
3. Finish any recordings. Choose **Copy to new profile** or **Verify existing
   copy**. Keep the source files available throughout the check. If a source
   changes, refresh the preview and review it again. Missing audio is flagged
   for **Locate** in Library. Keep the originals until you have played the copies.
4. Stop playback and choose **Switch profile… → Switch and restart** when
   ready. Check your teams, station, volume, schedules and saved audio.
   Alerts start off and schedules start paused. Disable matching rules and
   alerts in the old apps before enabling them here. Check a full week of
   recurring shows before retiring either app.
5. To undo the switch, disable new jobs and alerts, finish recording and open
   the same dialog. Choose **Roll back… → Roll back and restart**. The previous
   profile and DVR reopen together. New recordings stay in the imported copy.
   Restore any old rules you disabled only after the rollback.

Each reviewed copy lives under `imports/<id>/` in Qt's local application data
directory. It contains working `profile/` and `dvr/` directories plus separate
`backup/metadata/` and `backup/audio/` copies. Only Yakker's settings are
copied from the shared desktop shell. Keep these directories private. Station
and recording data can include stream addresses. Keep another backup on a separate disk
for protection against disk failure.

### Command-line review

Put `--migration` first. Each command returns JSON. Replace `REVIEW_ID` with
the preview's `token` and use the same priority options for staging. Both
options accept `desktop` (default), `widget` or `current`.

```sh
./build/a-sports-app --migration preview --sports widget --radio desktop
./build/a-sports-app --migration stage --sports widget --radio desktop --token REVIEW_ID
./build/a-sports-app --migration verify --token REVIEW_ID
```

To switch from the command line, fully quit A Sports App first, including
any background session. Use `--migration activate --token REVIEW_ID` and
reopen live mode. To restore the previous profile, quit again and use
`--migration rollback --token ACTIVE_ID` with the preview's `active` value.
Verification compares a staged copy to its original snapshot. Once you use
a profile, its settings and DVR can change.

For a rehearsal, add `--workspace /absolute/path` to every command. The
workspace substitutes `config/live` and `data/dvr` for the original profile
and library. Under `legacy/`, the importer looks for
`sportray-desktop/profile.json`, `sportray-widget/sportray.json`,
`yakker-desktop/desktop.json`, and `yakker-widget/{shell,stations}.json`.
Each Yakker directory can also contain `recordings.json` and `library.json`.
Use copies with valid local audio paths. Importing doesn't search for files
elsewhere or move the originals. Workspace selections apply only to that
workspace.

## Record and replay

In **Radio**, press **Record** and choose the station and duration. You can keep
listening to WEEI while recording 98.5. The red dot
on **Library** means a recorder is active. Choose the named recording in the
player to open that job in Library. **Stop playback** ends listening. Use
**Stop recording** in Library to end a capture early.

- **Listen from beginning** opens an active recording once the first audio
  pages are ready. Pause, rewind or change speed while it keeps recording.
  At the current end, the player waits for more audio. When recording ends,
  playback continues from the same position. Use **Go live** to tune to the
  recording station while capture is in progress. In compact Library, select
  the active row to start or resume. Use **Manage** for more controls.
  The recorder holds your position in memory until it saves the finished
  recording. A recorder crash can lose that position. Clips and bookmarks
  become available after the file is finalized.
- **+15 min** and **+30 min** move the deadline for this capture only. The
  recorder checks capacity and upcoming bookings before extending it.
- **Auto overtime** is optional on individual game schedules and team rules.
  Keep the app open and the league enabled for live updates. In the last
  five minutes, fresh live or delayed status adds 15 minutes. A confirmed
  final starts the configured postgame padding, even if the game ends
  early. Explicit manual extensions are honored. The limit is two hours
  past the original padded deadline. Without fresh updates, the recorder
  keeps its last deadline.
- **Library → Reliability** groups related parts and shows actual and planned
  lengths, outcomes, storage and upcoming conflicts. The conflict review
  covers active captures and each schedule’s next known occurrence.
- **Record a game** from its **Details** panel. Check the station and title,
  end time, time zone and overtime padding. A game starts with a three-hour
  window plus 30 minutes of padding. If the feed moves the start while you
  are reviewing, compare the start times.
  **Use new game time** moves the window and keeps the edited duration.
  **Keep my times** leaves it in place. Review the padded window before saving.
  Saved schedules use the times you confirmed. Check for later postponements.
- **Record by team** in **Library → Schedules** opens your favorites and saved
  rules. You can also start from a matchup in **Details**. Select a team,
  review the timing and press **Record this team**. Each rule starts with
  three hours of game time, five minutes early and 30 extra minutes.
  The default duration is fixed. Enable **Auto overtime** to follow game status.
  You can have up to 16 team rules. Favoriting a team alone never records it.
  - The app checks today and the next two days while running. It uses saved
    game or team choices and published game listings, including alternate
    stations. If only the usual station is known, it waits unless you turn on
    **Allow usual station** for that team. A station can substitute other
    programming online or outside its broadcast area.
  - Review the upcoming list for each decision. **Skip game** makes an
    exception and **Restore** removes it. The app checks for time and station
    changes up to the start of the capture window. Incomplete schedule data
    cannot confirm a cancellation. If both teams have rules, one recording
    uses the longer duration and the larger padding on each side.
  - Existing bookings take priority when the recorder is full. Check
    **Schedules** for problems such as insufficient space. Removing a rule
    withdraws its upcoming bookings unless another rule covers the game.
    Disabling its league pauses the rule. Captures already underway continue,
    and saved recordings stay in the Library.
  - Keep the app running to discover games and update bookings. The Linux
    login recorder can carry out saved bookings after you quit the app.
    Stay signed in and keep the computer awake. Other setups need the app
    open for the recording itself.
- **New schedule** in Library supports one-time and weekly shows. Review the
  capture window, estimated space and conflicts before saving. The **Schedules**
  tab lists upcoming times and missed runs. A missed run links to storage,
  the recorder, the matching schedule or its recording details. Saved schedules retain the stream
  address they were given. Edit a schedule to pick up a changed custom URL.
- **Start early** gives the station time to connect. Try 10 seconds for a
  weekly show and increase it if that station takes longer. A **Partial**
  label can mean some of that extra time was lost. Library tells you whether
  capture began during pre-roll or after the scheduled start. Check the
  actual end time separately.
- **Keep the computer awake.** By default the app needs to stay running for
  schedules and captures. On Linux you can use the [login recorder](#unattended-recording)
  to quit the app while recording. If interrupted, the recorder can continue
  in a linked part during a recoverable window. Library shows the capture
  interval for partial recordings and estimates the gap between linked parts
  when both timestamps are known. A gap in live audio is lost.
- In **Library**, **Continue** puts the current show first, then the most
  recently heard shows. **Unplayed** means the recorder has no saved
  listening progress. **Played** shows completed listens. While a capture is
  running, select **Recording** (**Rec** in compact mode) to find it.
  **Schedules** puts the next capture first, including any early start.
- **Recordings** groups files from one interrupted
  broadcast in a single row. **Resume show** continues where you left off,
  skipping missing files. **Replay show** starts at the first available part.
  Press Enter in the list to use the show action. **Previous** and **Next**
  let you inspect each file without interrupting playback. Search for
  “missing” to find a file to reconnect.
  Compare **Planned show**, **With padding** and **Actual capture** to check
  what ran. An unknown end means the recorder didn't observe the stop.
  Bookmarks, clips, renames and deletion apply to the selected part.
  Choose 0.75× through 2× in 0.25× steps. Leave the bookmark name blank
  to use the playback time. Selecting saved audio replaces live playback
  and clears that rewind buffer. The player names the live station that
  will replace the saved audio.
  While any game is protected, the Library uses station names and generic
  bookmark labels to avoid revealing results in saved titles.
- **Bookmarks** collects marks from every recording. Search by bookmark,
  show or station, then use **Play from here** or **Show recording** to
  return to the exact part. Confirm removal to delete a bookmark.
- **Clip** freezes up to two minutes of buffered radio
  or a recording. The initial selection covers up to 30 seconds at the playhead.
  Use the top handles for the range and the lower waveform for fine adjustments.
  Zoom in, click a moment and press **I** or **O** to set the start or end.
  Preview either edge, play the selection once or **Loop** until you press **P**.
  Export to a new `.opus` file. Existing files are never overwritten.
- **Trim a copy** in Clips starts with the full clip selected. Export to a
  different file to keep both edits. Each copy remembers its starting
  position in the original recording, even after several trims.
- **Play original** in Clips opens the source recording at the start of the clip,
  including the correct part of a recovered show. Use **Locate file** on a
  missing recording to reconnect it after a move. **Remove entry** keeps the
  file on disk. **Delete audio** asks before erasing the audio.
- Under **Recording settings → Storage settings**, choose the folder for
  future recordings, the library limit, free space reserve and up to three simultaneous recordings. The initial limits
  are 5 GiB and 1 GiB respectively. Qt’s local application data directory
  holds `dvr/recordings.json` and, by default, `dvr/Audio`. Keep this directory
  private. Schedules can contain plain-text stream addresses. The recorder
  has its own single-writer lock and leaves Yakker's library alone.

### Unattended recording

Open **Library → Recording settings** to check the next
schedule, storage and recorder connection. Choose **Refresh** after fixing a
problem. All three Linux features below start off.

- **Start recorder at login** installs a
  private copy of the audio helper for this library and starts a systemd user
  service. You can quit the app and reopen it during a capture. Stay signed
  in. Turn off matching schedules in Yakker to avoid duplicate recordings.
  If disconnected, choose **Retry**. The app waits for the owner to reconnect
  instead of starting a second recorder.
- **Prevent sleep during capture** uses `systemd-inhibit` only while recording.
  It cannot wake a sleeping computer for a scheduled start.
- **Recording notifications** use `notify-send`. Choose starts and outcomes
  independently. Finish, failure and missed recordings count as outcomes.
  Messages omit titles, stations and scores regardless of spoiler settings.

Choose **Switch to local recording** while idle before switching profiles.
To refresh the private helper after an update, switch to local and enable
login recording again. Local recording and metadata recovery also work
without systemd.

### Back up the recording library

In **Library → Recording settings → Back up or restore metadata**,
choose **Back up now** or export to a new JSON file. The library keeps up
to eight verified snapshots, including automatic backups. Keep exported files
private because they include file paths and stream addresses. **Back up audio
files separately.**

With recording, saved playback and clip editing stopped, preview a restore
from a snapshot or trusted file. Check the available and missing audio counts.
Confirm within five minutes. Changed files or library edits require a fresh
preview. Restoring replaces storage settings and schedules and **pauses all
restored schedules** for review. It preserves current recordings, clips,
bookmarks and edits when the index is readable. A damaged index can only
recover entries in the backup. Restoring leaves audio files untouched.

## Scores and standings

**Following → Daily agenda** brings together today’s favorite and watched
games, available broadcasts, reminders and recording schedules, plus recent
recordings from the last 24 hours. It stays on today when you browse
another date. Choose **Back to Following** to return to the featured game.

Open **Teams** to enable the NBA, NFL, NCAA football, NCAA men’s basketball,
Premier League or MLS alongside the default NHL and MLB. The team picker
includes 269 teams, with selected colleges. A scoreboard can also show
teams outside the picker. All 269 picker entries have bundled logos. The
college set also covers opponents outside the picker. A team without a local
mark gets an abbreviation badge. The app makes no network requests for art.

Following uses the game’s location. Local skylines cover 21 markets.
For example, a Cowboys game in Arlington shows Dallas even if you’re listening
to WEEI. Switch to the compact player and you’ll see Boston instead.
Fenway Park, Yankee Stadium and the United Center
keep their own artwork for supported games. Chicago gets ice for NHL games
and hardwood for NBA games. Neutral sites, unknown markets and conflicting
locations use a sport-specific scene.
Selecting a league in Scores or Standings changes the scenery without changing your featured game.

In **Following**, open **All followed** to focus on one favorite team or
league. A league includes the games you already follow, including individual
watches. Changing dates keeps the filter. On a quiet day, use **Upcoming**
or **Recent results** to open the schedule for your favorites or selected
team, when available.

In Scores, filter by league, search by team
name or abbreviation, or turn on **Live only**. A changed score briefly
highlights its row when Motion is on. Final results show W and L when there
is a clear winner. Protected games hide those cues and disable Live only.

- **Teams → Order leagues** sets the priority of followed leagues beneath
  favorite teams and individually watched games. **Order favorites** changes
  team priority. Use **Undo** within eight seconds to reverse the last
  favorite edit or watch change.
- **Calendar** previews the selected day. Pick a
  matchup to feature it or choose **Open scores** for the day. **Back to
  agenda** restores the selected row and scroll position.
  **Details** opens a matchup directly from a calendar or schedule. A
  **Schedule only** label means the daily scoreboard has no unique match.
  You can still read the available facts and press Escape to return to the
  same row. Hidden scores stay protected.
- **Favorites schedule** combines the
  first 32 eligible favorites and lists a matchup once when you follow both
  teams. The first page covers 14 days back through 20 days ahead. Page by
  35 days in either direction or choose **Today** to reset. The coverage
  strip shows seven dates around the selection. Pick a date to center it
  and see the games on that day. Missing games
  on a partial day can still appear on a later refresh.
- **Details** offers favorite and watch actions,
  provider links, period or inning summaries and available statistics.
  Pregame NHL and NBA records and the last five verified results use data
  already available to the app. Odds start off.
- For a live or completed game, choose **Box score** to switch between the
  two teams’ players, **Team stats** to compare totals, or **Scoring** and
  **Play-by-play** to read recent events. Coverage varies by game. These
  tabs stay hidden while the score is protected. **Overview** keeps the
  listening, recording and score controls together.
- Opening a report requests that game from its score provider. The open
  live report refreshes about once a minute. If an update fails, its last
  successful time stays visible. Closing Details clears the report. The
  event lists show up to 50 scoring events and 80 plays, newest first.
  MLB Stats provides at-bat summaries. NHL times are elapsed in the period.
- **Standings** covers the six non-college leagues. Choose a row for that
  team’s page. Protected leagues are excluded from standings and agendas.
- **Provider status** on Scores and Standings
  shows the last success, next check, failures, shared pauses and MLB
  fallback. While browsing another date, switch between that day and
  **Live today** without refreshing the feed.
- **New scores window** opens up to three extra
  windows. Each has its own date and filters. Selecting a matchup opens it
  in the main window. All windows share the player, provider queue, watches
  and spoiler settings.

### Team pages

Select either team logo in Following or choose **Team page** from a
filtered team, **Teams** or **Details**. Switch between **Upcoming** and
**Results**, or choose a specific date. When available, **Standings** opens
the team’s group and highlights its row. **Record by team** opens the
recording form with that team selected.

**Radio** distinguishes today’s listings from the team’s usual station and
your saved preference. **Set preferred station** saves your choice without
playing audio. **Listen** starts the station. To link playback and score
protection to one matchup, listen from that game instead.

### Personalization

In **Settings → Personalization**, choose which of the five screens opens
on the next live launch. Following is the default. An explicit `--view`
takes precedence. **Compact**, **Standard** and **Comfortable** change row
spacing immediately in Following, Scores and separate scores windows.

**Window at launch** opens the **Full** window, the **Compact** player or
the **Last view** you used. Last view remembers which size mode you left
open. Launch screen still determines which tab you see in the full window.
**Stay on top** applies only to compact mode. On native Wayland the desktop
controls window stacking, so the switch is disabled.

**Reorder favorites** sets the team priority used by Following. Turn on
**Favorites first in Scores** to apply that priority to the full slate as
well. **Reset to defaults** restores Following, Standard spacing and the
usual Scores order. It also restores Full at launch and turns off Stay on
top. It keeps your teams and their saved priority.

## Radio

### Compact player

Press **Ctrl+E** to switch between the full window and a radio player
with the station’s scenery. Resizing or switching views keeps your place
in the stream. The featured game and its score stay in the full window.

- **Listen** has station selection, a favorite heart, replay controls and
  volume. **Record** offers preset durations. Click **Recording** to
  review and end a recording. **Stop** ends playback independently.
  **Sleep** sets or cancels the sleep timer.
- **Library** opens recordings and clips. Choose a saved item to play it
  in the compact player. The dot on Library indicates an active recording.
- **Schedules** lists recording rules. Choose a rule to edit it in the
  full window. **Manage** opens the corresponding full Library section.

### Presets and recent stations

Favorite stations double as presets. Select **Favorites** with the **All**
category and an empty search. Use the arrows on a station row or focus the
list and press **Alt+Up** or **Alt+Down** to move it. In compact mode,
**Presets** opens a row of logos. Use the arrows to see more stations.

Press **1–9** or **0** for the first ten presets. **Last station** (**Last**
in compact mode) or **L** returns to the previous station you heard.
When stopped, a selection waits for Play. Switching a live stream clears
its rewind buffer. Preset and Last shortcuts leave saved playback alone.

**Recent** shows up to ten stations, newest first. The app saves station
IDs locally after playback starts. Browsing, failed connections and
playing a recording leave this list alone. Select **Clear recent** and
confirm **Clear all?** to forget the list without changing favorites.

### Finding stations

Click the station name in compact mode
or press **Ctrl+K** to find stations. Combine words in any order, such as
`Hub Boston`. Press **Down** to focus results, **F** to toggle a favorite and
**Enter** to choose. **Escape** closes the compact picker without expanding.
Favorites appear first. Select **Favorites** to see only those stations, then
narrow the list with **Sports**, **News** or **Custom**. **Add** saves
a direct MP3, AAC or HLS address and favorites the new station. City,
country and station website are optional. Search includes the website host
and path. Stream addresses, website queries and fragments stay out of search.
The arrow beside a station’s name on Radio opens its website in your browser.
Custom addresses are stored in plain text in `live/stations.json`. Use
public URLs without credentials or access tokens. Editing a station leaves the
current connection alone until you tune it again. Muting and restarting keeps
the player silent. Unmute restores the previous listening volume when available.

**Listening options** sets 5, 15 or 30 minutes of history or **Live only**.
Reducing history can discard earlier audio. Pausing in live-only mode opens
a temporary buffer until you return to live. Set a sleep timer for 1–240
minutes. It stops playback even if you switch stations. Captures keep running.
A full quit clears the timer. In **Recording settings**, save a default
duration of 1–720 minutes for new recordings and schedules. The initial value is 60 minutes. Games keep
their three-hour window and padding.
Where available, stream titles appear near the live edge. Pairing, delayed
playback and score protection can hide them to avoid spoilers.

### Station health

Open **Radio → Station health** or **Settings → Audio → Station health**.
Choose **Check** beside a station, or check all bundled stations one at a
time. Stop the scan with **Stop** or by closing the panel. Select **Issues**
to review recent failures. Custom stations are excluded from the scan.

- A check connects to the broadcaster and decodes a short sample silently.
  It uses up to seven seconds and 12 MiB per station. **Audio detected** means
  the stream delivered playable audio from your connection. It cannot
  confirm game coverage or predict a blackout.
- **Automatic checks** are off by default. When enabled, the running app
  checks at most one due bundled favorite per minute while idle. Results
  stay in memory for six hours, or 30 minutes after a failure. Closing the
  app clears them. Normal playback can also update a station's status.
- If an established station disconnects, the player retries up to eight
  times with increasing waits. **Retry** reconnects in place and keeps
  buffered audio, volume and pause position. After the last attempt, the
  player waits for you to retry or choose another station.
- A failed stream remains available for retry. If the same matchup has a
  matching alternative, **Other feeds** opens its Listen choices. Selecting
  a different feed for this session leaves your saved choices and recording
  schedules intact.

For a separate public catalog check, run
`python3 tools/check-stations.py build/a-sports-audio` with the path to the
built helper. Append one or more bundled IDs to limit the check.

### Diagnostics

**Settings → Diagnostics** previews playback, recorder, scheduler and storage
status. Refresh the preview or save the displayed report to a new local
`.txt` file. The report excludes station names, URLs, file paths, scores,
recording titles, logs and audio. The app sends nothing automatically.

## Desktop and alerts

**Settings → Notification center** keeps the last 100 game alerts, reminders
and recording outcomes on this device. Search the list, open an entry or
confirm **Clear all**. The list uses local references and applies the
current spoiler settings whenever you open it. Clearing it leaves alert
preferences and recordings intact.

Open **Settings → Alerts, ticker & desktop** in live mode. The ticker, tray mode
and alerts start off for a new profile.

- **Ticker** shows live games from Following even while you browse another day.
  Choose the top or bottom edge and scroll speed. Extra games scroll unless
  Motion is off. Hover, press **P** or use the tray to pause. Arrow keys step
  through games. Select a matchup to open it. On Wayland, automatic placement
  needs a compatible compositor and LayerShellQt. Otherwise use the drag handle.
- **Desktop** cycles between **Exit on close**, **Always use tray** and
  **Keep if busy**. The last choice keeps the app running for playing or
  paused audio, local recordings, team rules and enabled local schedules. Reopen from
  the tray or launcher. Without a tray, closing quits. **Ctrl+Q** requests
  quit even in tray mode. The login recorder runs independently.
- **Alerts** covers favorite teams and watched games. Following an entire
  league adds games to the ticker without sending alerts for all of them.
  Choose starts, score changes, close games, finals and pregame reminders
  (5, 15, 30 or 60 minutes). A close game is a live game entering a tie or a
  one-point margin. Quiet hours use local time and can cross midnight.
  Snooze lasts an hour unless you resume early. Protected games, stale data
  and historical slates stay silent. Suppressed events stay suppressed after
  restart. Enable alerts in only one app while testing alongside Sportray.
- **Team alerts** lets each favorite override the five alert switches. Either team
  can trigger an alert. A watched game also uses the global switches.
  All teams share the reminder time. Removing a favorite clears its overrides.
- Choose **Desktop** or **In app** and use **Send test** to check delivery,
  even with alerts off. Desktop delivery falls back to an in-app banner when
  unavailable. Select the alert to open the game. Linux D-Bus identifies each
  alert separately. Qt tray clicks identify only the most recent message.
- **Pregame reminders** offer **Listen**, **Record** and **Game details**
  in the app and on Linux desktops that support notification buttons. A
  regular click on the reminder opens game details. Choose **In app** for
  the full set of buttons on desktops that only show the message.
  - **Listen** starts a single listed or saved feed when the player is idle
    and there are no warnings. When there are multiple choices, an
    unconfirmed station, a warning or an existing session, review the
    station in the picker first.
  - **Record** opens a one-time recording for review. Check the station and
    timing before saving. An active team booking for the game suppresses
    this shortcut. Without a matching station, only game details are offered.
  - Keep the app running before the reminder is due. It checks listings for
    eligible matchups while you browse other dates and checks again when you
    click. A reminder expires when the game starts or its time changes.
- **Sportray** reviews options missed by an earlier import from its original
  backup. It preserves saved choices and existing team customizations. Turn
  alerts off to apply the listed settings. A previously disabled reminder
  stays off even if you recover a 60-minute lead. No reimport is needed.

Media keys control the focused app. Linux builds with Qt D-Bus also publish
an MPRIS player named `ASportsApp`. It shows the station name or **Saved audio**
and the current playback rate. Switching recordings changes the track ID
without exposing the recording title. The optional
[Omarchy widget](integrations/omarchy/README.md) uses that same player.
The standalone app works without Quickshell.

On Linux, **Settings → Appearance → Omarchy accent** follows the desktop
accent as the theme changes. Dark colors are lightened for readability.
The default mint returns if the theme is missing or unreadable. The option is off by
default. It works independently of the widget and preserves **Soft dusk**
or your chosen background treatment.

## Listen alongside a game

On Radio, click the matchup to open **Game day**. In compact mode the
link replaces the station location when there is room. Live scores stay
in the full window. Disable the links under **Listening options**.

An explicitly paired game takes priority. A station selected on its own
can show **Listed broadcast** for a single fresh, unambiguous game listing.
That label does not guarantee the online stream carries the game or turn
on automatic spoiler protection. Use **Listen** on the matchup to pair it.

Choose **Game day** from Following or the matchup’s **Details** to keep
one game open. The view starts with play-by-play when available. Switch to
scoring, team stats or the box score without leaving the player. Before
kickoff, **Next station** cycles through available broadcasts without
tuning. **Listen** starts the displayed station. **Record game** opens a
draft so you can review the station and times before saving.

Pausing or rewinding a linked broadcast hides the score and all four
report tabs. Resume or go live when ready. Only **Reveal score** brings
the result and reports back.

1. Feature a matchup from Following or Scores. **Listen** starts the station
   immediately if there's one match. With multiple matches, pick a feed by
   team or station. Hover over **Listen** or open **Details** to see the
   station, side and reason for the match. If no station matches, the button
   stays hidden. Details flags any listed side missing from the player.
2. The app checks saved choices, game-specific radio listings and then
   documented team stations and UK rights.
   An unconfirmed suggestion comes from a usual team station or a UK time
   slot. A listing identifies the scheduled broadcaster. The online stream
   can carry different programming, and some games have regional limits.
   **Club schedule** means the home or away team published a station for
   that matchup and start time. For example, Columbus can switch from
   97.1 The Fan to 93.3 The Bus. **Bundled team listing** identifies a
   saved NHL assignment when a fresh schedule is unavailable. If two games
   list the same station, the app flags the overlap. It skips a usual
   station when another team may need it at the same time.
   **Listen** tunes the current stream, even before kickoff. It leaves preferences
   and score visibility alone when starting at the live edge.
3. For a manual choice, open **Details → Game radio settings** even when there's no match.
   Choose **This game only** or either team, check **Protect this game from
   the start** and press **Listen**. Protection defaults to on in this dialog.
   Pausing or rewinding protects the linked game even if you opted out of
   initial protection. Choosing a team replaces the override for that game.
4. Click the matchup under the station name in Radio to return to it while
   it is on the selected slate. The **Listening on** button reopens game radio settings.
   Stop or select another station to unlink. Saved choices and protection
   survive. Reopening a pairing on the same station keeps its rewind buffer.

**Hide score** also works without audio. Protected games keep their team
names, venue and TV listings. Scores, clocks and game status stay hidden
across views and restarts until **Reveal score**. Go live never reveals a
result. The broadcast may still be behind the scoreboard.

For every game, enable **Settings → Hide all scores**. Revealing
one game under this setting shows it for this session. Other games remain
hidden. If you want to avoid seeing scores before selecting a game, turn on
global protection in advance.

## Offline modes

- `--mode demo` shows the original scenes and simulated controls, including
  Record and Clip. Close the window to reset it. The Fenway image above
  comes from this mode.
- `--mode sample` plays *Ballpark*, an original 64-second instrumental loop,
  with the demo scores. Selecting a station saves a preference while the
  sample keeps playing. Stop returns to the beginning.

## Build

Use a C++20 compiler, CMake 3.21 or newer and Qt 6 with Quick, Quick
Controls, Widgets, Network, SVG, JPEG, WebP and a working TLS backend. Tests use Qt Test,
Qt Quick Test and Python 3 for DVR and provider integration checks.
The helper uses Go 1.24 or newer and a C compiler for cgo. Use Make on
Linux and macOS. On Windows use the MSVC Qt kit, MinGW-w64 GCC for cgo
and Ninja for Opus.

The first audio build downloads Go modules and checksum-pinned Opus
1.5.2 and libopusenc 0.2.1 archives. For an offline build with cached Go modules, pass
`-DSPORTS_OPUS_ARCHIVE=/path/to/opus-1.5.2.tar.gz` and
`-DSPORTS_OPUSENC_ARCHIVE=/path/to/libopusenc-0.2.1.tar.gz` to CMake.
Both libraries are linked statically. Develop on current Qt. Linux checks cover Qt 6.12.1
and 6.8.3. CMake still accepts 6.5, which hasn't been verified. Native
Windows and macOS checks are pending.

For a direct build with Qt on the CMake prefix path, run

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release --parallel 4
ctest --test-dir build -C Release --output-on-failure
```

The helper belongs beside the executable, including inside the macOS app.
For a Qt-only demo without Go, use a separate build directory.

```sh
cmake -S . -B build/demo -DCMAKE_BUILD_TYPE=Release -DSPORTS_BUILD_AUDIO=OFF
cmake --build build/demo --config Release --parallel 4
```

## Explore

| Shortcut | Action |
| --- | --- |
| Ctrl+1 | Feature an MLB game, preferring followed games (Red Sox in the preview) |
| Ctrl+2 | Feature an NHL game, preferring followed games (Bruins in the preview) |
| Ctrl+3 / Ctrl+4 | Open Radio / Recordings. In compact mode, open the station picker / Library |
| F1 | Show keyboard shortcuts in live mode |
| Ctrl+K | Search stations from any main view |
| Ctrl+N / Ctrl+W | Open a scores window from the main window / close the extra window |
| Ctrl+F | Search Scores, Radio or the current Library list |
| Down | Move from the filter to the score list |
| Up / Down, Page Up / Down, Home / End | Move between score rows |
| Left / Right | Change day from a focused score row |
| Enter / W | Open Details / toggle Watch from a focused score row |
| Ctrl+Z | Undo the last favorite or watch change outside text fields |
| Ctrl+E | Toggle between the full window and compact player |
| Space | Play or pause |
| 1–9 / 0 | Choose a favorite station by position in Radio, Library or compact mode |
| L | Return to the last station in Radio, Library or compact mode |
| Alt+Up / Alt+Down | Move a station in the unfiltered Favorites list |
| P / M | Play or pause / mute in Radio, Library and compact mode |
| Left / Right, [ / ] | Adjust volume by 5% or skip 30 seconds in the player views |
| G / R | Go live / start or retry a stopped or failed station |
| Ctrl+R / Ctrl+B | Review a new recording / add a bookmark while playing a recording in full view |
| C or Ctrl+Shift+C | Clip buffered radio or trim a playing recording or clip |
| I / O | Set clip start / end at the cursor or preview playhead |
| Left / Right in clip editor | Nudge a focused handle or cursor by 50 ms. Hold Shift for one second |
| P / Ctrl+P in clip editor | Preview once / loop the selection. Press either again to stop |
| Escape | Dismiss an overlay, expand the player or return to Following |

The desktop header groups Following,
Scores and Standings on the left, followed by Radio and Library. A translucent
background marks the current screen. The toolbar on the right contains
Teams and leagues, Refresh scores, Settings and Compact mode. Refresh
respects provider limits. In offline modes the first two buttons open the
scene chooser and switch sample slates.

In Radio, switch between Favorites and All stations, search, or click a
heart. The sliders button opens Settings.
Use the back arrow or Escape to return from a settings panel. In a narrow
desktop window the player keeps mute and output selection. Open Radio for
the volume slider.

The compact player starts at 480 × 480. Drag the scene to move it and the
bottom-right corner to resize it. Below 414 logical pixels in height it
switches to a shorter layout that fits at 480 × 320 or as small as 360 × 240.
Resize it taller to switch back. The app remembers the compact size
for this profile across launches, separately from the full window.

On Omarchy with Hyprland, live mode uses `hyprctl` to float the compact
player at your preferred size. Press **Ctrl+E** again to return to a tile
if you started tiled. A full window that started floating stays floating.
This affects only the app’s main window and leaves desktop rules alone.

Other tiling desktops may override the requested size. You can float the
window manually. In a large tile the scenery fills the available space
and the controls stay at their usual size.

## Test playback and rendering

To check window placement on Linux, run
`python3 -B tests/hyprland_windowing.py build/a-sports-app`.
The test runs Hyprland inside a private virtual KWin display with a
temporary profile, isolated session buses and silent audio. It needs
`kwin_wayland`, Hyprland with Lua dispatchers, `hyprctl`, `dbus-daemon`
and `wtype`. Set `KWIN_PREFIX` for a staged KWin installation.

The Linux runtime benchmark measures idle,
visible, hidden, compact and paused playback with a local stream and silent
output. It uses a temporary profile and recording library.

Run `bin/test` to build and run the offscreen suites. Local HTTP servers
need loopback access. The default suite uses score fixtures and silent
playback, with no requests to public feeds. To test the native device
at zero volume with the local MP3, run

```sh
./build/a-sports-app --mode sample --audio-smoke-test
```

For a longer Linux check, run `python3 tests/scene_endurance.py build`.
The test listens to one local stream and records a second while cycling
through all 21 city scenes 32 times. It reports resident memory for Qt and the
audio helper, then exercises saved playback, bookmarks and clip export.
Use `--cycles` to change the number of passes.

To check native output routing on Linux without physical speakers, run
`python3 tests/output_linux.py build/a-sports-audio`. This opt-in test
requires PipeWire, pipewire-pulse, WirePlumber with its policy profile,
pactl and dbus-daemon. It uses a private audio server, two virtual outputs,
a loopback station and the local MP3. It checks the destination of the
actual playback stream, the paused cursor and recovery when a device
disappears between discovery and selection.

For an optional Linux check of WEEI and 98.5 through a muted
native device, use a temporary test profile with the following command.

```sh
SPORTS_CHECK_STATIONS=1 SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= \
  ./build/live_audio_tests publicStations
```

To check public scoreboards, standings, club radio listings and a Bruins schedule, run
`QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/scores/score_tests -input scores/checks`.
This uses the production request limits and may take several minutes.

The game-night tests replay hockey and baseball in live mode with synthetic scores
and local MP3 streams. Set `SPORTS_GAME_CAPTURES` to an existing absolute
directory when running `bin/test -R '^live_audio$'` to save the pairing,
protected matchup, radio and compact views for each sport. The radio test
also captures both compact layouts, the minimum size and saved playback.

Use the capture options to render a specific scene. Demo captures freeze the
animated waveform. Live captures request scores and wait five seconds.

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/a-sports-app --view radio --size 1400x1120 --capture /tmp/radio.png
```

Available views are `following`, `hockey`, `radio`, `compact`, `scores`,
`standings` and `library`.
Each scene uses a single still image with a horizon-aware crop, a softened
copy sampled under each glass panel and a separate layer of native controls.
Radio and Library show local skylines
for all 51 bundled stations across 21 markets.
For a custom station, include the region when a city name is ambiguous.
Examples include `London, UK`, `Columbus, OH`, `Cleveland, OH` and `Dublin, Ireland`.
Other markets keep the gradient. You can listen to a station from another
city without changing the featured game’s background.
A native build converts the PNG masters once with Qt. The resulting files
stay in the build directory. The app embeds only the selected versions,
loads scenes as needed and keeps all artwork available offline.
See [artwork notes](assets/README.md) for sources and packing details.

## Install a Linux build for your account

Use a trusted AppImage generated by this project and keep its
`.inventory.json` alongside it. The installer executes the AppImage to
extract it. The inventory checks for damage and does not establish authorship.
Close the app and back up your profile and recordings before upgrading.

```sh
python3 tools/install_linux.py --install /path/to/a-sports-app-0.1.0-linux-x86_64.AppImage
```

Open **A Sports App** from the desktop launcher or run
`~/.local/bin/a-sports-app`. The installer verifies the extracted files
under `~/.local/opt/a-sports-app` before switching versions. It leaves your
data and login recorder alone and refuses to overwrite a different launcher.
After installing a second build, use `python3 tools/install_linux.py --rollback`
with the app closed to switch back. The older build must understand your
current profile. Keep new recordings when restoring any older settings.

For unattended recording, [refresh the private helper](#unattended-recording)
while idle after upgrading or rolling back. Check the next recording time.

## Check an installed build

Use [package-appimage](bin/package-appimage) for Linux or [package-native](bin/package-native) on Windows and macOS. Run either with `--help` for staging and upgrade options.

With a deployable Qt SDK, build and install into a fresh directory. The
[desktop workflow](.github/workflows/desktop.yml) includes the native steps
for each OS, including ad hoc signing on macOS. A manual run with
`check_upgrades` enabled builds a pinned earlier revision in a separate
directory on Windows x64 and both Mac architectures. It checks the extracted
candidate against that installation using disposable profiles and recordings.

```sh
cmake -S . -B build/package -DCMAKE_BUILD_TYPE=Release -DSPORTS_DEPLOY_QT=ON
cmake --build build/package --config Release --parallel 4
cmake --install build/package --config Release --prefix "$PWD/build/stage"
python3 bin/check-package "$PWD/build/stage"
```

The check compares installed notices with the checkout and verifies the
application version. Each packaging script also inspects the extracted
helper with Go and saves a file inventory
beside the archive and checksum. Use the matching checkout for package tests.

The check clears SDK search paths, starts the installed app from a temporary
directory, decodes every background and its glass sample, captures three
views and tests local playback on silent output. It also runs a loopback
recording, restores a deliberately truncated test library, reconnects a moved
file, verifies playback and rolls back the test profile. It requires Python
with assertions enabled and uses only temporary data.

For an upgrade rehearsal add `--previous /path/to/previous-install` to
`bin/check-package`. Use a trusted, extracted package for the same OS and
architecture. That installation creates and activates the fixture profile.
The candidate then opens it, checks favorites, active rules, saved progress,
alerts and speaker delays, recovers the library and rolls back. Linux also
tests an older login recorder during a capture and updates its private helper
while idle under an isolated service manager. Both installations remain in place.

On Linux, measure startup and cycle the artwork using the same build’s
test driver and the installed Qt libraries. Keep the matching SDK available
for the driver's Qt Test library. The app package excludes test modules.
Add `--motion` for crossfades.

```sh
bin/benchmark-artwork build/stage --tests build/package/live_score_tests
```

### Make a Linux test archive

On Linux x86-64, use the Release build from the previous section. The
[packaging script](bin/package-linux) stages into an empty directory,
archives the tree with normalized timestamps and ownership, then extracts it
under a path with spaces and accented characters. It runs the installed
checks on that copy before saving the archive and SHA-256 file. Supply a new
output directory for every run.

```sh
bin/package-linux build/package build/release-1
(cd build/release-1 && sha256sum -c a-sports-app-linux-x86_64.tar.gz.sha256)
```

Add `--previous /path/to/previous-install` to rehearse an upgrade. The
default archive timestamp is the Unix epoch. Set `SOURCE_DATE_EPOCH` for
a fixed release timestamp. Repeat packaging from the same binaries with
the same GNU tar, gzip and file modes to compare checksums. A checksum
detects changes to a local copy. Public distribution still needs signing,
license review and testing on other systems.

### Where to make changes

- [Window setup](src/backend.cpp) registers the QML types and installs
  per-window image providers. The [UI build rules](ui/CMakeLists.txt) keep
  the deployment scan focused on production views. The original demo and
  local MP3 remain offline tests for layout and audio.
- [Score fixtures](scores/tests) exercise providers, imported preferences
  and dialogs. Keep their mock window properties in sync with
  [Main.qml](ui/Main.qml). [QuickItems](tests/QuickItems.h) finds the visible
  player when both the dock and Radio have controls with the same name.
- [Recorder fixtures](tests/recorder_helper.py) share a bounded client for
  the audio helper. Keep stream URLs, library contents and full protocol
  replies out of failure logs. [Diagnostics](src/diagnostics.cpp) exports
  only a reviewed list of status messages.
- [Profile](src/profile.h) and [station](src/stations.h) limits apply to
  both live writes and import checks. The legacy adapters handle source
  formats separately. Run `bin/test` after changes to either path.
