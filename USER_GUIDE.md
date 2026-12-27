# A Sports App user guide

[Build and launch](README.md#try-it) · [Keyboard shortcuts](#explore) · [Development guide](DEVELOPMENT.md)

| I want to… | Where to start |
| --- | --- |
| Follow a team | [Scores and standings](#scores-and-standings) · [Team pages](#team-pages) · [Personalization](#personalization) |
| Hear a game without spoilers | [Game day and score protection](#listen-alongside-a-game) · [Match radio to TV](#audio-output-and-delay) |
| Listen to radio | [Find a station](#finding-stations) · [Presets](#presets-and-recent-stations) · [Compact player](#compact-player) · [Network speakers](#network-speakers) |
| Save a broadcast | [Record now](#record-and-replay) · [Game and team schedules](#record-games-and-teams) · [Weekly shows](#schedule-a-show) · [Unattended recording](#unattended-recording) |
| Revisit a play | [Resume and bookmark](#play-saved-audio) · [Make a clip](#clips) · [Back up the library](#back-up-the-recording-library) |
| Set up the app | [Desktop and alerts](#desktop-and-alerts) · [Import from Sportray and Yakker](#import-from-sportray-and-yakker) · [Offline modes](#offline-modes) |
| Troubleshoot audio | [Station health](#station-health) · [Diagnostics](#diagnostics) |

## First launch

The Linux desktop entry starts live mode. A direct launch without arguments
opens the offline preview. The original live profile stores preferences in `live/profile.json`
under Qt’s application configuration directory. Sample mode uses a separate
`profile.json`. Each profile supports one writer. Captures, diagnostics and
demo sessions leave both profiles alone. Legacy data is imported only on request.

On your first live visit to Following, **Choose teams** opens the team
editor. **Find a station** takes you to Radio with search focused and
playback stopped. **Browse scores** opens the scoreboard without following
any teams. New profiles start without team favorites. You can change your
selections at any time. Existing and imported favorites are preserved.

Live mode checks scores on startup.
Open **Teams** to reorder favorites, pick other teams, follow a whole
league or turn a league off. Browse dates with the arrows and click the
date to return to today. The **Watch** star adds an individual game to
Following. A filled star means you’re already watching it.
Click a matchup or press **Enter** or **Space** on its row to feature it.
A tinted row in Following marks the featured game. Press **D** for details
or **W** to toggle Watch. When the row shows **Listen** or the headphones,
click it or press **Shift+Enter** on the matchup to hear the broadcast.
For the game already paired to your player, **Radio** takes you back to the
existing stream, keeping your position and rewind history.
Choose **Auto-select** to let the app pick the featured game again.
On the featured matchup, **Game day** opens plays, stats and radio controls.
**Details** opens the matchup information, broadcasts and reminders.
The eye button hides or reveals the score. The star adds or removes a watch.

During a session, switching tabs keeps your searches, filters and scroll
positions where possible. Press **Esc** to leave the daily agenda or
recording reliability view before leaving its tab. Closing a dialog returns
keyboard focus to the control that opened it when it is still available.

Find favorite stations in **Radio**. The player docks below the other tabs when you start listening
or recording. It stays visible during pauses and reconnection. When only a
recording is active, click its status to open **Library**.

The desktop header groups Following,
Scores and Standings on the left, followed by Radio and Library. A translucent
background marks the current screen. The toolbar on the right contains
Teams and leagues, Refresh scores, Settings and Compact mode. Refresh
respects provider limits. In offline modes the first two buttons open the
scene chooser and switch sample slates.

In Radio, switch between Favorites and All stations, search, or click a
heart. In a narrow desktop window the player keeps mute and output
selection. Open Radio for the volume slider.

### Find a setting

Open the sliders button in the toolbar and start typing. Search matches
words in any order, including alternate names. Try **Sonos**, **sleep
timer**, **spoilers**, **recording folder** or **scroll speed**. Use **Up** or **Down** to reach
the last or first match. Press **Enter** to open a destination. Search
for **profile backup** for preferences or **metadata backup** for the
recording library.

| Settings group | What you can change or review |
| --- | --- |
| Appearance | Background, startup screen, compact preferences, row spacing, contrast, motion and optional Omarchy accent |
| Scores & following | Teams, leagues and score protection |
| Game alerts | Reminders, team overrides and notification history |
| Audio | Rewind, sleep timer, output devices, delay and station health |
| Recording | Recorder, storage limits, login recording and metadata backups |
| Desktop | Score ticker, tray and what happens when you close the window |
| Data & support | Profile backups, import, earlier Sportray settings when available, app updates, shortcuts and diagnostics |

Use **Ctrl+F** to select the search text and **↑** or **↓** to move
through results. From the search field, **Enter** opens the first matching
panel. If the first result is a switch, Enter focuses it so you can decide
whether to change it. Use **Back** or **Escape** in a panel to return to
your search. Escape in Settings clears the query, then closes Settings.

### Profile backups

In live mode, **Settings → Profile backups** lists up to eight verified
copies of the active profile. Each includes favorites, preferences and
custom stations, including their private stream addresses. Treat these
files like the profile itself. Each profile has its own local history.

The app checks for changes when you open the profile and saves copies
after edits. Changing the volume or tuning a station does not create a
new copy on every adjustment. Choose **Back up now** to save the current
state. Identical copies are skipped.

Choose **Preview** to see what would change. Stop playback and wait for
any recording or clip edit to finish. **Restore and restart** saves a
copy of the current profile before replacing preferences and custom
stations. It keeps current team recording rules, skipped games and alert
history. [Recording metadata](#back-up-the-recording-library) has its
own recovery screen. Audio files are never copied into a profile backup.

If damaged settings prevent startup, close the app and preserve the
damaged files separately. In the affected profile's `profile-backups`
folder, choose one known-good snapshot and copy its `profile.json` and
`stations.json` together into the profile directory. Reopen and review
your settings. This manual fallback replaces both files in full.

### App updates

Open **Settings → App updates** in live mode to see your installed version
and source revision. A `-dev` suffix identifies a development build.
The default build has no trusted update channel. It makes no update requests.
Use your original installation method until you have a build with a trusted
release key. If the app directs you to a package manager, use that manager.

On a build with updates enabled, choose **Check now** or turn on **Check
daily while the app is open**. Daily checks are off by default. A mint dot
on Settings signals an available or downloaded update. You decide when to
download and install it. The app checks the signed release information and
verifies the package and its inventory before offering it for installation.

- **Managed Linux installation** · Choose **Restart and install**. Stop
  playback first, including paused or delayed audio. Finish any clip edits
  and wait for active recordings to finish. The app also waits if a capture
  is due within ten minutes, including pre-roll, or it can't verify recorder
  status. Return to this panel when ready and choose the action again.
  A failed startup triggers rollback. You can also
  [switch back manually](DEVELOPMENT.md#install-a-linux-build-for-your-account).
- **Portable Linux, Windows and macOS** · Choose **Show download**. Keep the
  package and its inventory together. Close the app, keep your previous copy
  and install the complete package, including the matching audio helper.
  **Show download** verifies the files again before opening the folder.
  For Windows and Mac ZIPs, extract to a fresh location. Keep the previous
  copy until you’ve checked the new build and your recording schedule.

Your [Linux login recorder](#unattended-recording) can keep running across
an app update. Use **Update Recorder** separately between shows, then
confirm the next capture time.

## Offline modes

- `--mode demo` shows the original scenes and simulated controls, including
  Record and Clip. Close the window to reset it.
- `--mode sample` plays *Ballpark*, an original 64-second instrumental loop,
  with the demo scores. Selecting a station saves a preference while the
  sample keeps playing. Stop returns to the beginning.

## Scores and standings

Use **Live only** on Following to show current games within your team or
league filter. **Show all** brings the schedule back if nothing is live.
The filter clears when score protection would reveal hidden game status.
Scheduled game times use your system’s short time format.

**Following → Daily agenda** brings together today’s favorite and watched
games, available broadcasts, reminders and recording schedules, plus recent
recordings from the last 24 hours. It stays on today when you browse
another date. Choose **7 days** to see today and the next six days. Each
enabled schedule contributes all known airings within those seven local
dates. Select a standalone booking to open that airing in **Week ahead**.
Game bookings appear alongside their matchups. An older recorder may
provide only the next booking for each schedule. Open a future game for details, or choose
**Today** to return to the daily view. The schedule can be partial while
team data loads. **Back to Following** returns to the featured game.

When there’s room below the featured game, Following shows the next
scheduled favorite or watched game from today and the available week,
a recording in progress, your most recently unfinished show, the next
booking and items needing review. Open **Daily agenda** in a shorter
window to see the summary. Open the game summary for
the agenda or the recording summary for the weekly plan.

Open **Teams** to enable the NBA, NFL, NCAA football, NCAA men’s basketball,
Premier League or MLS alongside the default NHL and MLB. The team picker
includes 269 teams, with selected colleges. A scoreboard can also show
teams outside the picker. All 269 picker entries have bundled logos. The
college set also covers opponents outside the picker. A team without a local
mark gets an abbreviation badge. The app makes no network requests for art.

Following uses the game’s location. Local skylines cover 30 markets,
including Baltimore, Charlotte and both sides of the Kansas City metro area.
The Bay Area shares San Francisco artwork, including games in Santa Clara
and San José. South Florida uses Miami, and games in St. Petersburg use
Tampa. A game needs a recognized venue or location to select a city.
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

In **Scores**, switch between **List** and **Grid**. The main window remembers
the last layout. In Grid, select a card for **Game day**. When the provider
includes live details, you can see runners and outs, possession and down,
power plays, or the basketball period and clock. Stale games lose their live
situation. Protected cards hide scores and game progress.
A mint marker identifies a live game in the list. When a search or filter
leaves the scoreboard empty, **Reset filters** brings back all games for
that date without removing pins or favorites.

Pin games from different leagues with the pin icon, then choose **Pinned**.
The filter respects the current date, league and search. Pins are shared by
all windows and stay on this device until removed. You can keep up to 32.
**Clear pins** removes them across all dates. Press **Ctrl+Z** within eight seconds to undo.
Pinning leaves your Following
list and alerts alone. Use **Watch** to follow a game and get eligible alerts.

**Listen** uses a matching station or opens the broadcast choices. **Record**
opens a draft for review. A linked recording can offer **Play**, **Resume**,
**Pause** or **Replay** directly from the card. When an extra window shows a
different date from the main one, open the card first to load that day's
broadcasts in Game day.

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
  already available to the app. Read each team’s results from left to
  right, starting with the latest. A dash means the app couldn’t verify a
  complete run of five results for that side. Odds start off.
- For a live or completed game, choose **Box score** to switch between the
  two teams’ players, **Team stats** to compare totals, or **Scoring** and
  **Play-by-play** to read recent events. Coverage varies by game. These
  tabs stay hidden while the score is protected. **Overview** keeps the
  listening, recording and score controls together.
  With a report tab focused, press **Left** or **Right** to switch tabs.
  **Home** and **End** jump to the first and last tabs. **Page Up** and
  **Page Down** scroll the report in Details and Game day.
- Opening a report requests that game from its score provider. The open
  live report refreshes about once a minute. If an update fails, its last
  successful time stays visible. Closing Details clears the report. The
  event lists show up to 50 scoring events and 80 plays, newest first.
  Stay at the top to follow new plays. Scroll down to keep reading the
  same play as updates arrive. If that play leaves the feed, the view
  returns to the newest play. Highlighted scores mark scoring events.
  MLB Stats provides at-bat summaries. NHL times are elapsed in the period.
- **Standings** covers the six non-college leagues. Choose a row for that
  team’s page. **Up** and **Down** move between teams. Press **Right**
  to reach a team’s favorite button and **Left** to return to the team.
  Protected leagues are excluded from standings and agendas.
- **Provider status** on Scores and Standings
  shows the last success, next check, failures, shared pauses and MLB
  fallback. If a feed fails, the empty view explains what happened and
  shows the next automatic check when available. Previous results stay
  marked stale. **Retry** respects provider pauses and rate limits.
  While browsing another date, switch between that day and
  **Live today** without refreshing the feed.
- **New scores window** (the window icon in narrow views) opens up to three extra
  windows. Each starts in **Scores**. Choose **Following** in one window
  to see your favorites, watches and followed leagues. Use **All followed**
  to narrow the list to a team or league. Switch back to **Scores** to
  restore that window’s previous league filter. Each window keeps its own
  date, search, layout, **Pinned** and **Live only** choices. Selecting a matchup opens it in
  the main window. All windows share the player, feeds, watches and
  spoiler settings.
- **Ctrl+Shift+N** brings an existing Following window forward without
  changing its date, search or team. If none is open, it starts one for
  today. The window icon beside the compact player’s headphones does the
  same thing. With three Scores windows open, switch one to Following
  or close one to make room.

### Team pages

Select either team logo in Following or choose **Team page** from a
filtered team, **Teams** or **Details**. Switch between **Upcoming** and
**Results**, or choose a specific date. When available, **Standings** opens
the team’s group and highlights its row. **Record by team** opens the
recording form with that team selected.

Team pages can show a season record from current standings, up to five
recent results (newest first) and three upcoming opponents from the loaded schedule.
Select **Recent** to jump to the latest result or **Next** to go to the
next scheduled game. Underlined dates mark days with games.
Broadcast choices and matching recordings link to the player and Library.
Standings can filter to favorites and display recent form, streaks,
division ranks and playoff information when supplied.

**Radio** distinguishes today’s listings from the team’s usual station and
your saved preference. **Set preferred station** saves your choice without
playing audio. **Listen** starts the station. To link playback and score
protection to one matchup, listen from that game instead.

### Personalization

In **Settings → Personalization**, choose which of the five screens opens
on the next live launch. Following is the default. An explicit `--view`
takes precedence. **Compact**, **Standard** and **Comfortable** change row
spacing immediately in Following, Scores and separate scores windows.

**Window at launch** offers **Full**, **Compact**, **Last view** and
[**Tray**](#widget-first-startup). Last view remembers which size mode you left
open. Launch screen still determines which tab you see in the full window.
**Stay on top** applies only to compact mode. On native Wayland the desktop
controls window stacking, so the switch is disabled.

**Reorder favorites** sets the team priority used by Following. Focus
a favorite in the team editor and press **Ctrl+Up** or **Ctrl+Down** to
move it. Focus stays on that team after the move. Turn on
**Favorites first in Scores** to apply that priority to the full slate as
well. **Reset to defaults** restores Following, Standard spacing and the
usual Scores order. It also restores Full at launch and turns off Stay on
top. It keeps your teams and their saved priority.

Open **Settings → Background** to compare treatments
on the current scene. **Soft dusk** is the default. Choose **Original** for the
full sunset colors, or try **Dimmed**, **Warm sepia**, **Blue hour** or **Black & white**.
Click a treatment or use the left and right arrow keys to switch immediately.
Live and sample profiles remember the choice across restarts. It also applies
to compact mode and detached score windows. Logos and controls keep their colors.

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

Use the back arrow or **Esc** after opening a team, broadcast choices or
game radio settings from a matchup. You can return to the same game and
station choice without tuning. Scores and available feeds refresh on return.
The close button dismisses the panel.

Pausing or rewinding a linked broadcast hides the score and all four
report tabs. Resume or go live when ready. Only **Reveal score** brings
the result and reports back.

**Radio → On air now** shows today's live games with matching feeds, even
when Scores is on another date. Use the arrows to browse, then choose
**Listen** or **Game day**. Radio keeps your selected matchup when you visit
another tab or switch player sizes, as long as the game is still listed.
Games with hidden scores stay out of this row.
**Scores → Has radio** filters the current board to games with available feeds.
Protected games keep their place even after the game ends.

Pin matchups in Scores and open **Pinned games** in Radio or the compact
player with the pin button or **Ctrl+Shift+P**. Pick a station to switch
once without changing saved choices. This picker hides scores and shows
only today’s pins with a usable broadcast.

1. Feature a matchup from Following or Scores. **Listen** starts the station
   immediately for a single match with no failure, conflict or local flag.
   With multiple matches, pick a feed by
   team or station. Hover over **Listen** or open **Details** to see the
   station, side and reason for the match. If no station matches, the button
   stays hidden. Check **Details** or **Game day** to see why. A listed
   station may be missing from the player, or a usual station may have
   another game at the same time. **Browse stations** opens the directory
   without starting playback. A manual choice does not confirm coverage.
2. The app checks saved choices, game-specific radio listings and then
   documented team stations and UK rights.
   An unconfirmed suggestion comes from a usual team station or a UK time
   slot. A listing identifies the scheduled broadcaster. The online stream
   can carry different programming, and some games have regional limits.
   **Club schedule** means the home or away team published a station for
   that matchup and start time. Listings with multiple matching stations
   keep the alternatives available. The app checks schedules for
   14 NFL clubs, including the Ravens and Rams.
   For example, Columbus can switch from
   97.1 The Fan to 93.3 The Bus. **Bundled team listing** identifies a
   saved assignment for an exact matchup and start time. The Toronto
   Raptors alternate between Sportsnet 590 and TSN Radio 1050. A newer
   game listing takes priority, and a rescheduled tipoff invalidates the
   saved match. If two games list the same station, the app flags the
   overlap. It skips a usual station when another team may need it at
   the same time. A shared station
   or a saved choice that differs from a listing keeps other feeds visible.
   In **Details** or the station picker, select **Wrong broadcast?** and
   choose **Different program** or **Region blocked**. If the listing
   refreshes while you’re choosing, the controls stay with that station
   as long as it remains available for this game. A flag applies only to
   this game and this device. The app prefers another
   available feed and leaves current playback and existing bookings alone.
   If the paired station is blocked or carrying a different program, flag
   it and choose **Other feeds** in the player to review available alternatives.
   Select **Clear flag** to undo it. Flags expire after seven days, and
   the app keeps at most 64. No report is sent to the broadcaster.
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

## Radio

In **Radio**, press **Play** for the selected station, initially WEEI. While stopped, choosing
a station queues it for Play. During playback, choosing one retunes immediately.
Switch tabs or press **Ctrl+E** for compact mode. Pause, skip
30 seconds or choose **Go live** to catch up.

Hover over the waveform to see how far behind live you would be. For a
recording, the preview shows the position and total length. Drag to choose
a spot and release to seek once. A paused player stays paused. With the
waveform focused using **Tab**, **← / →** skip 30 seconds, **Page Up / Down**
move forward or back a minute and **Home / End** move to the available limits.
When a navigation tab has focus, **← / →** change tabs. In the rest of the
player, they adjust volume.

Pause holds your place until it ages out of the selected history window.
Stop and retuning clear that history. Changing games leaves the radio alone.
When you pair a game, the player shows its team abbreviations next to the
playback status, even while you browse another league. Click the station
artwork to return to Radio.
Online programming depends on the broadcaster and can differ from the
local game broadcast.

### Compact player

Press **Ctrl+E** to switch between the full window and a radio player
with the station’s scenery. Resizing or switching views keeps your place
in the stream. The featured game and its score stay in the full window.
When you switch with **Ctrl+E**, keyboard focus follows the playback
control you were using if it’s available in the new layout.
If a station reconnects while you’re paused, the player shows both states.
The buffering message leaves your playback position alone if you click it.

**Listening in the background.** Switching workspaces keeps the station
playing. The compact window’s **×** follows the same close setting as
the full window. If you have a system tray, choose **Settings → Desktop
and alerts → Keep if busy** to keep playing or stay paused when you
close the window. Choose **Always use tray** if you also want game
alerts after closing an idle player. Reopen from the tray or launcher.

- **Listen** has station selection, a favorite heart, replay controls and
  volume. **Record** offers preset durations. Click **Recording** to
  review and end a recording. **Stop** ends playback independently.
  **Sleep** sets or cancels the sleep timer.
- **Library** opens recordings and clips. Choose a saved item to play it
  in the compact player. The dot on Library indicates an active recording.
  Click the playback rate to cycle through speeds. **Bookmark** saves your
  place while a recording is growing or finished. On finished audio,
  **Clip** opens the full editor at the
  current position. For an existing clip, choose **Trim a copy**.
- **Schedules** shows the next program in the schedule’s time zone.
  **Capture** shows the actual recording window when it includes extra
  time before or after the show. Overnight entries include both dates.
  Choose a rule to edit it in the full window. **Manage** opens the
  corresponding full Library section.

On **Library** and **Schedules**, the bottom bar shows the current station
or saved audio. Use its play or pause button without leaving the list.
Select the title to return to **Listen**. **Ctrl+4** focuses the compact
**Library** tab, where the arrow keys move between tabs.

When a game reminder appears on **Listen**, the banner identifies the
current station or saved show. Playback controls stay available underneath.

The compact player starts at 480 × 480. Drag the scene to move it and the
bottom-right corner to resize it. The station artwork and controls grow
gradually as you resize from 480 × 320 to 480 × 480. The whole player
scales down to fit windows as small as 360 × 240. The app remembers the compact size
for this profile across launches, separately from the full window.
Expanding the player restores a previously maximized or full-screen view.
**Ctrl+1** and **Ctrl+2** return to the full window for baseball and hockey.

On Omarchy with Hyprland, live mode uses `hyprctl` to float the compact
player at your preferred size. Press **Ctrl+E** again to return to a tile
if you started tiled. A full window that started floating stays floating.
If you tile the compact player yourself, the app keeps its last floating size.
This affects only the app’s main window and leaves desktop rules alone.

Other tiling desktops may override the requested size. You can float the
window manually. In a large tile the scenery fills the available space
and the controls stay at their usual size.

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

Search for a team by name, nickname or abbreviation.
**Usual station** means a team normally airs there. In the full Radio
view, **Listed** means a current live game names that station for the
team. A listed station can still substitute other programming online.

Choose **Details** beside a station in Radio to see its usual teams,
today’s available games and any known regional limits. **Game day**
opens the matchup. **Check stream** checks for audio without playing it.
Opening details leaves the current station alone. **Listen** starts the
selected station. Protected games stay out of the listings.

Click the station name in compact mode
or press **Ctrl+K** to find stations. Combine words in any order, such as
`Hub Boston`. Press **Down** to focus results, **F** to toggle a favorite and
**Enter** to choose. **Escape** closes the compact picker without expanding.
If no station matches your search, **Show all stations** clears the query
and filters without changing playback. Select the station name or artwork
in the bottom player to return to Radio.

When you return to the full Radio window, the directory keeps your search
and filters. If you resize the window, it uses the station at the top of
the list to find your place again.

Favorites appear first. Select **Favorites** to see only those stations, then
narrow the list with **Sports**, **News** or **Custom**. **Add** saves
a direct MP3, AAC or HLS address and favorites the new station. City,
country and station website are optional. Station names can use up to
256 UTF-8 bytes and stream addresses up to 4,096 bytes. Search includes the website host
and path. Stream addresses, website queries and fragments stay out of search.
The arrow beside a station’s name on Radio opens its website in your browser.
Custom addresses are stored in plain text in `live/stations.json`. Use
public URLs without credentials or access tokens. Editing a station leaves the
current connection alone until you tune it again. Muting and restarting keeps
the player silent. Unmute restores the previous listening volume when available.

Right-click the volume slider to mute or unmute. With the slider focused,
use the arrow keys for five percentage points or Page Up and Page Down for ten.
Home sets volume to zero and End sets it to maximum.

### Listening options

On **Radio**, open **Listening options** (**Options** in narrow windows).
Choose **Live only** to listen without keeping a rolling rewind history.
For instant replay, choose 5, 15 or 30 minutes. The default is 30 minutes.
Reducing history can discard earlier audio. In **Live only**, pause to keep
your place for up to 15 minutes. **Go live** clears that temporary history.

Set a sleep timer for 1–240 minutes. It stops playback even if you switch
stations. Captures keep running.
A full quit clears the timer. In **Recording settings**, save a default
duration of 1–720 minutes for new recordings and schedules. The initial value is 60 minutes. Games keep
their three-hour window and padding.
Where available, stream titles appear near the live edge. Pairing, delayed
playback and score protection can hide them to avoid spoilers.

### Audio output and delay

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

### Network speakers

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

### Station health

Open **Radio → Station health** or **Settings → Audio → Station health**.
Choose **Check** beside a station, or use the scan button for the current
filter. **Favorites** checks just your bundled favorites. **Issues → Retry
bundled** rechecks recent failures, removing recovered stations from the
list. A failed recheck keeps the previous warning until it expires.
Stop the scan with **Stop** or by closing the panel. Custom streams are
contacted only when you check them individually.

- A check connects to the broadcaster and decodes a short sample silently.
  It uses up to seven seconds and 12 MiB per station. **Audio detected** means
  the stream delivered playable audio from your connection. It cannot
  confirm game coverage or predict a blackout.
- **Automatic checks** are off by default. When enabled, the running app
  checks at most one due bundled favorite per minute while idle. Results
  stay in memory for six hours, or 30 minutes after a failure. Closing the
  app clears them. Normal playback can also update a station's status.
- If an established station disconnects, the player retries up to eight
  times with increasing waits. Choose **Retry** or press **R** in the
  player to reconnect in place. The app keeps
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

## Record and replay

The **Library** header shows which recorder is running and whether it is
ready. Select **Last saved** to open the latest successful show, **Next**
to review schedules (including any early start), or **Last issue** to
investigate a missed or incomplete capture. **Storage used** opens
storage settings. **Reliability** shows more of the recording history.

In **Radio**, press **Record** and choose the station and duration. You can keep
listening to WEEI while recording 98.5. The red dot
on **Library** means a recorder is active. Choose the named recording in the
player to open that job in Library. **Stop playback** ends listening. Use
**Stop recording** in Library to end a capture early. Check the station
and recording times before confirming. If two recordings use the same
station, the compact player directs you to Library to choose one.

If **Library** says **Recorder unavailable**, check the message before
starting a new recording. After fixing folder access, choose **Retry**.
If the recorder reports an index problem, open **Recording settings**
to review your recovery options. Your library may still contain recordings.

- **Listen from beginning** opens an active recording once the first audio
  pages are ready. Pause, rewind or change speed while it keeps recording.
  At the current end, the player waits for more audio. When recording ends,
  playback continues from the same position. Use **Go live** to tune to the
  recording station while capture is in progress. In compact Library, select
  the active row to start or resume. Use **Manage** for more controls.
  The recorder holds your position in memory until it saves the finished
  recording. A recorder crash can lose that position. Press **B** in Radio, Library or the compact player to save a bookmark.
  The recording continues. Replay a saved mark from Library once that
  part of the audio is available. Clips require a finalized file.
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
  covers active captures and the next seven local dates. Open
  **Week ahead** to review individual overlaps.
  A single playable part that you stop early appears under **Stopped**.
  If the final part ended before the scheduled finish, the details show
  how early it ended separately from any gaps between parts.
  The details identify whether the Stop request came from Library or
  the compact player. **Control unknown** means the recorder saved the
  request without its source, as can happen with an older recording
  or if the app closed before the file was finalized.
  A failure or gap stays visible as an issue. For a linked weekly show,
  check the rule and its next airing even if you stopped today’s capture.

### Record games and teams

- **Record a game** from its **Details** panel. Check the station and title,
  end time, time zone and overtime padding. A game starts with a three-hour
  window plus 30 minutes of padding. If the feed moves the start while you
  are reviewing, compare the start times.
  **Use new game time** moves the window and keeps the edited duration.
  **Keep my times** leaves it in place. Review the padded window before saving.
  Saved schedules use the times you confirmed. For a linked one-time
  booking, **Library → Schedules → Review** compares the saved time and
  station against fresh data for today or the date you’re browsing.
  A different start may reflect a time you chose. A reported postponement
  or cancellation leaves the booking in place until you edit or remove it.
  If a game is protected, missing or ambiguous, check the listing yourself.
  Applying a new time or feed changes the draft only. Review and save
  to confirm. Playback stays on your current station.
- If broadcast options change during review, check the selected station.
  **Use listed station** switches only the recording draft. You can keep
  your own choice and continue listening without interruption. Review
  again before saving. In **Schedules**, a game-linked booking can also
  show a different listed station when the matchup is available.
- **Record by team** in **Library → Schedules** opens your favorites and saved
  rules. You can also start from a matchup in **Details**. Select a team,
  review the timing and press **Record this team**. Each rule starts with
  three hours of game time, five minutes early and 30 extra minutes.
  The default duration is fixed. Enable **Auto overtime** to follow game status.
  You can have up to 16 team rules. Favoriting a team alone never records it.
  - The app checks today and the next six local dates while running. It uses saved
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

### Catch up on a game

Open **Game day** or **Details** for a matchup with a recording. Choose
**Listen from beginning**, **Resume recording** or **Replay recording**.
If you have more than one recording, **Next recording** changes the
selection without interrupting playback. **Start over** returns to the
first playable part. **Live radio** tunes the station instead.
The **Library** link opens the selected recording.

A new one-time game booking offers spoiler protection in the recording
form. For team rules, enable **Library → Recording settings → Protect new
team bookings** before the app books the game. Existing bookings keep
their settings. Protection survives restarts, playback and schedule
updates until you choose **Reveal score**. For an existing booking, use
**Hide score** on its matchup.

When the app knows both teams, **Library → Recordings** offers league,
team and matchup filters. Search also accepts team names and codes.
Game filters and marks disappear while scores are protected. The app
links broadcasts by game ID. A manually recorded station or an old file
without that ID remains available in Library.

### Game moments

Open **Game day → Moments** for a recorded matchup, or select the
recording in **Library** and choose **Game moments**. For older games
the app may need to load the original date in Scores. Choose **Next
recording** to switch between broadcasts of the same game.

- **Play** beside a scoring play or chapter starts up to 12 seconds before
  its estimated position. Playback continues until you pause or stop.
  **Play-by-play** and **Scoring** also offer jumps beside timed events.
- **Radio +0 s** adjusts the position of the call in this broadcast. If the
  announcer is 20 seconds behind the event, tap **+** four times. This
  adjustment lasts for this view and leaves speaker delay alone.
- **Clip** opens the editor with up to 12 seconds before and 18 seconds
  after the moment selected. Adjust either handle and preview before saving.
- Bookmarks jump directly to the saved position. The radio adjustment
  does not move them. If a recording was interrupted, each mark stays
  with its original file.

Chapters start at the first timed play available for a period, quarter,
half or half inning. The app requires a provider timestamp and a matching
finished recording with reliable timing. Gaps, overlapping parts and
large timing discrepancies can leave a play without a button. The NHL
feed gives game clocks only. Use **B** for hockey and for any call you
want to find again. **Library → Bookmarks** works without a game report.

Hiding the score removes event navigation until you reveal it. While
score protection is active, the Library hides the link and uses generic
bookmark names.

### Week ahead

**Library → Week ahead** shows capture times in your local time zone for
today and the next six days. These include early starts and extra time.
The list covers saved bookings. Team rules can add more games as new
listings arrive. Use the refresh button after reconnecting the recorder.

- **Conflicts** shows bookings that need more recording slots than you
  have, including overlaps with recordings already underway. The warning
  identifies the stations and the overlap time. **Edit** changes a single
  booking. **Edit rule** changes the recurring schedule. Adjust the time
  or padding and review it before saving.
- **Skip once** leaves a weekly rule enabled and skips just that show
  on the selected date. **Restore** puts it back. Both actions are
  available before the capture window starts, including any early start.
  Skipped airings stay visible here and leave the weekly agenda. If
  your login recorder predates this feature, update it while idle first.
- The space estimate counts every requested capture with padding, plus the
  remaining time on active recordings. It excludes skipped shows and
  includes conflicting bookings in case you resolve them. **Storage** opens
  the library limit and free disk reserve. Actual file sizes vary, and
  overtime can increase the estimate.

### Schedule a show

- **New schedule** in Library supports one-time and weekly shows. Review the
  capture window, estimated space and conflicts before saving. The **Schedules**
  tab lists upcoming times and missed runs. A missed run links to storage,
  the recorder, the matching schedule or its recording details. Saved schedules retain the stream
  address they were given. Edit a schedule to pick up a changed custom URL.
- If every recording slot is booked, choose **Edit times** to move the
  window or **Remove padding** to drop both the early start and extra time.
  Review again to see whether the overlap remains. These changes affect
  only the draft. **Save despite warning** leaves other bookings in place
  and the recorder may miss the show.
- A space warning shows how much more room the recording needs under the
  library cap or on disk after the free space reserve. When a shorter
  recording could fit, **Try … min** adjusts the end time and keeps the
  padding. Review the new estimate, or check [Storage](#storage) to change
  the folder or limits. Actual file sizes vary.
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

### Play saved audio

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
  The top row offers **Continue listening** for an unfinished recording,
  **Recording now** for an active one and a shortcut to the next schedule.
  Choose a recording and expand **Recording details** for timing and file
  information. Compare **Planned show**, **With padding** and **Actual capture** to check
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

### Clips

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
  missing recording to reconnect it after a move.
- Select a saved recording or clip and open **File actions** to rename it
  or reveal a playable file in its folder. **Remove entry** keeps the file
  on disk. **Delete audio** asks before erasing the audio. Stop playback
  first to make removal available.

### Storage

Under **Recording settings → Storage settings**, choose the folder for
future recordings and allow up to three simultaneous recordings. The
library limit starts at 5 GiB and the free space reserve starts at 1 GiB.
Qt’s local application data directory
holds `dvr/recordings.json` and, by default, `dvr/Audio`. Keep this directory
private. Schedules can contain plain-text stream addresses. The recorder
has its own single-writer lock and leaves Yakker's library alone.

### Review recording cleanup

Under **Recording settings → Review recording cleanup**, select 7, 30
or 90 days to preview older, fully played shows. The age starts at the
later of recording end or last playback. This feature defaults to off.
**Each deletion requires your confirmation.** Review removes no files
on its own.

Select **File actions → Keep** on a recording to exclude it. Cleanup also skips current
playback, incomplete or missing recordings, multipart shows, bookmarked
audio and recordings used by clips. Keep applies to this cleanup list.
You can still delete a recording manually. Keep choices, cleanup settings
and the local game index remain on this device across profile restores.

### Recording alerts

Enable **In-app recording alerts** in **Library → Recording settings** for
a banner when a capture starts or ends or needs attention. Open the banner
to inspect the recording or Reliability. Banners work while the app runs.
They omit game and station names. On Linux, the app skips categories
already handled by the recorder's enabled system notifications.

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
If the installed recorder differs from the app’s version, **Update Recorder**
appears. Confirm while idle between scheduled shows. The app keeps login
recording enabled, checks the replacement and attempts to restore the previous
recorder if startup fails. Check the next scheduled time after an update.
If your filesystem cannot exchange the executables, switch to local while
idle and enable login recording again. Local recording and metadata recovery
also work without systemd.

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

## Desktop and alerts

### Widget-first startup

Choose **Settings → Personalization → Window at launch → Tray**. Next time
you start live mode, the player and scores run without taking a desktop
tile. Choose **Always use tray** in Desktop settings to keep them available
when closing the window. An explicit close preference takes priority.

- **Omarchy** has separate [radio](integrations/omarchy/README.md) and
  [score](integrations/omarchy-scores/README.md) dropdowns. Click the
  station icon to listen, right-click to pick a station or middle-click
  to play or pause. Click the sport icon to check games. A primary click
  on the separate tray icon asks Omarchy to toggle the connected radio
  widget, or scores when only that widget is connected.
- **Other desktops** use the system tray or macOS menu bar. Open the
  icon's menu for **Play**, **Change station**, **Volume** and **Following**.
  Right-click if your desktop reserves the primary click. Picking a station
  while stopped queues it for Play. While listening it retunes in place.
  Following summarizes up to twelve games and respects hidden scores.
  This menu needs a tray host, including on Plasma and GNOME. If none
  appears within four seconds the app opens a window so you can reach it.

Choose **Show A Sports App** in the tray menu or launch the running app
again to show its window. **Quit A Sports App** ends the session.

For a separate login shortcut use `a-sports-app --mode live --widget-first`.
It leaves an existing session alone. Use the installed executable's path
on your system. The regular launcher stays available for opening the
window. The flag is for live mode only, without `--view`, `--size` or
`--capture`. Choosing Tray does not register a login item by itself.

### Alerts and closing behavior

**Settings → Notification center** keeps the last 100 game alerts, reminders
and recording outcomes on this device. Search the list, open an entry or
confirm **Clear all**. The list uses local references and applies the
current spoiler settings whenever you open it. Clearing it leaves alert
preferences and recordings intact.

In live mode, **Settings → Game alerts** groups alerts and reminders.
Under **Desktop**, open **Score ticker** or **Tray & closing behavior**.
The ticker, tray mode and alerts start off for a new profile.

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
  (5, 15, 30 or 60 minutes). Close-game alerts trigger when a live game
  first meets its sport's late-game conditions. MLB uses a one-run margin
  from the eighth inning. Hockey uses one goal in the last five minutes,
  football eight points in the last five and basketball five points in the
  last three. Soccer uses one goal from the 75th minute. Ties qualify.
  Overtime counts. A missing regulation clock suppresses timed alerts.
  Quiet hours use local time and can cross midnight.
  Snooze lasts an hour unless you resume early. Protected games, stale data
  and historical slates stay silent. Suppressed events stay suppressed after
  restart. Enable alerts in only one app while testing alongside Sportray.
- **Team alerts** lets each favorite override the five alert switches. Either team
  can trigger an alert. A watched game also uses the global switches.
  Choose **Default** to follow the global reminder time or pick 5, 15,
  30 or 60 minutes for that team. If both teams or a game watch qualify,
  the earliest enabled reminder wins. Removing a favorite clears its overrides.
- Choose **Desktop** or **In app** and use **Send test** to check delivery,
  even with alerts off. Desktop delivery falls back to an in-app banner when
  unavailable. Select the alert to open the game. Linux D-Bus identifies each
  alert separately. Qt tray clicks identify only the most recent message.
- **Pregame reminders** offer **Listen**, **Record**, **Game Day** and **Game details**
  in the app and on Linux desktops that support notification buttons. A
  regular click on the reminder opens game details. Choose **In app** for
  the full set of buttons on desktops that only show the message.
  - **Listen** starts a single listed or saved feed when the player is idle
    and there are no warnings. When there are multiple choices, an
    unconfirmed station, a warning or an existing session, review the
    station in the picker first.
  - **Record** opens a one-time recording for review. Check the station and
    timing before saving. An active team booking for the game suppresses
    this shortcut. Without a matching station, **Game Day** and game
    details remain available.
  - Keep the app running before the reminder is due. It checks listings for
    eligible matchups while you browse other dates and checks again when you
    click. A reminder expires when the game starts or its time changes.
- **Sportray** reviews options missed by an earlier import from its original
  backup. It preserves saved choices and existing team customizations. Turn
  alerts off to apply the listed settings. A previously disabled reminder
  stays off even if you recover a 60-minute lead. No reimport is needed.

Media keys control the focused app. While audio is playing or paused,
Windows and macOS can also accept controls in the background. Stop playback
to release them. The app also releases background controls during clip editing.

- **Windows** tries each of Play/Pause, Stop, Previous and Next separately.
  If another app has claimed a key, the other keys can still work. Volume
  and mute stay with Windows.
- **macOS** shows the station name in Now Playing. Recordings and clips show
  **Saved audio** with playback progress when available. Use Play, Pause,
  Play/Pause or Stop to control playback. Previous and Next change stations.

Linux builds with Qt D-Bus also publish
an MPRIS player named `ASportsApp`. It shows the station name or **Saved audio**
and the current playback rate. Switching recordings changes the track ID
without exposing the recording title. The optional
[Omarchy widget](integrations/omarchy/README.md) opens a native radio popup.
Right-click its bar icon to find stations and middle-click to play or pause.
The popup shares favorites, replay, the sleep timer and recording controls
with the app through a local, user-only connection. Open **Library** to
play a recording or **Schedules** to review upcoming captures. The full app
handles editing. Closing the popup leaves playback running.
The standalone app works without Quickshell.

On Linux, **Settings → Appearance → Omarchy accent** follows the desktop
accent as the theme changes. Dark colors are lightened for readability.
The default mint returns if the theme is missing or unreadable. The option is off by
default. It works independently of the widget and preserves **Soft dusk**
or your chosen background treatment.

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

## Explore

Use these keyboard shortcuts in the full window unless a view is specified.

| Shortcut | Action |
| --- | --- |
| Ctrl+1 | Feature an MLB game, preferring followed games |
| Ctrl+2 | Feature an NHL game, preferring followed games |
| Ctrl+3 / Ctrl+4 | Open Radio / Recordings. In compact mode, open the station picker / Library |
| F1 | Show keyboard shortcuts in live mode |
| F6 | Focus the active tab in either layout. Press again to return to the previous control on that page |
| Left / Right, Home / End on a tab | Switch to the previous / next tab or jump to the first / last tab |
| Ctrl+Tab / Ctrl+Shift+Tab | Cycle forward / backward through sections in either layout |
| Ctrl+K | Search stations from any main view |
| Ctrl+N / Ctrl+W | Open a scores window from the main window / close the extra window |
| Ctrl+F | Search Settings, Scores, Radio or the current Library list |
| Down | Move from the filter to the score list |
| S / G | Open Standings / Calendar from Following or Scores, outside search and dialogs |
| Page Up / Down in game details | Scroll the overview or the current report |
| Up / Down, Page Up / Down, Home / End | Move between score rows |
| Left / Right | Change day from a focused score row |
| Shift+Left / Shift+Right | Move between adjacent cards in Grid |
| Enter or Space | Feature the focused matchup in List or open Game day in Grid |
| D / W | Open Details / toggle Watch from a focused score row |
| Shift+Enter | Listen from a focused game row or card, or return to its current radio session |
| Ctrl+Z | Undo the last favorite or watch change outside text fields |
| Ctrl+Shift+N | Show Following in a separate window |
| Ctrl+E | Toggle between the full window and compact player |
| Space | Play or pause when a focused control isn’t using Space |
| 1–9 / 0 | Choose a favorite station by position in Radio, Library or compact mode |
| Ctrl+Left / Ctrl+Right | Previous / next station in Radio, Library or compact mode. Unavailable during saved playback or clip previews. |
| L | Return to the last station in Radio, Library or compact mode |
| Alt+Up / Alt+Down | Move a station in the unfiltered Favorites list |
| P / M | Play or pause / mute in Radio, Library and compact mode |
| Left / Right, [ / ] | Adjust volume by 5% or skip 30 seconds in the player views |
| G / R | Go live / start or retry a stopped or failed station in Radio, Library or compact mode |
| B | Save a bookmark during recording playback in Radio, Library or the compact player |
| Ctrl+R / Ctrl+B | Review a new recording / name a bookmark while playing a finished recording in full view |
| C or Ctrl+Shift+C | Clip buffered radio or trim a playing recording or clip |
| I / O | Set clip start / end at the cursor or preview playhead |
| Left / Right in clip editor | Nudge a focused handle or cursor by 50 ms. Hold Shift for one second |
| P / Ctrl+P in clip editor | Preview once / loop the selection. Press either again to stop |
| Escape | Dismiss an overlay, expand the player or return to Following |
