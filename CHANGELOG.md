# A Sports App release notes

## 0.2.0 — in development

- The optional Omarchy widget now opens a native Listen, Library and Schedules popup. Right-click the bar icon to search stations and middle-click to play or pause. The popup shares the app’s playback and recording session.

- Right-click the volume slider to mute or unmute. With the slider focused, arrows adjust by five percentage points and Page Up or Page Down by ten. Quick adjustments accumulate while the player responds.

- Switching player sizes applies the new layout in one scale change. Radio and compact mode reuse their page definitions while releasing the previous page.

- Radio skips rebuilding team and broadcast lists when only the score or clock changes. The player reuses its mute and volume controls when you switch between compact and full Radio.

- Radio remembers your selection in On air now when you visit Scores or switch player sizes, as long as the game is still listed. Returning to live playback keeps the seek bar in place across different system fonts.

- Live only waits until you need a timeline to build waveform history. Repeated score checks with unchanged results skip rebuilding game and broadcast lists.

- Radio and the compact player now reuse the same playback buttons when you switch sizes. Keyboard focus stays on the corresponding control when it’s available.

- Switching to compact mode keeps the desktop navigation and station logos at their original size while hidden. On Linux with glibc, the player also clears unused script objects after settling in compact mode.

- Switching to compact mode skips drawing hidden icons. Browsing stations in several cities uses less memory for the frosted panels and keeps the same background detail.

- The compact player reuses its toolbar and reopens on Listen. Returning to Radio within a second keeps the station rows ready. Longer visits release the rows and reuse the default search and filter controls. The compact station picker still opens with a fresh search.

- Returning to Radio after a long compact session reuses the small team logos in On air now. Resizing the station directory skips intermediate logo sizes.

- Radio restores faster while scores change. The MP3 player keeps the final audio frame when a stream joins two individually tagged segments.

- Switching between Radio and the compact player takes less work during playback. Alternating rows and a stronger call sign make the selected station easier to spot.
- Following and Scores share clearer league labels. Hidden games keep a neutral badge, and venue and TV details stand out better against the skyline.

- Live only builds the rewind track when you pause and releases it when you return to live. Radio skips unused station controls when switching layouts. After Stop, the audio helper gives unused memory back during idle time.

- Radio leaves more room for stations when the rewind timeline is hidden. The compact player groups Favorite and Presets and gives Play more prominence.
- Following and Scores give longer team names more room. Standings highlights followed teams and lines up the links to team pages.
- The main tabs share the compact player's selection tint. Background transitions finish when you minimize the window. Linux builds with glibc can return unused memory after playback and recording stop.

- Skipping forward to the live edge keeps a small audio reserve to avoid a buffering gap. Live only sends fewer updates while you listen and shows the rewind timeline as soon as you pause.

- The compact player opens with fewer controls to build and returns unused memory after settling on Linux with glibc. Hidden playback skips waveform scans while keeping the playback clock and recorder up to date.
- Small Radio windows fit two stations beneath On air now. Compact Library and Schedules keep the playback bar separate at minimum size and give the program time more emphasis than recording padding.

- Returning from compact mode opens Radio faster and keeps your place in the station list, even after resizing. When you switch stations quickly, the scenery fades smoothly to the last city you picked.
- Play, pause and keyboard focus look consistent across player sizes. The compact player shows when a paused station is reconnecting. Clicking the buffering message leaves your playback position alone.

- Scores fits more games in narrow windows and waits for the selected leagues before offering to reset filters. Live game cards show the clock beside the live indicator.
- The compact player resizes smoothly between short and tall layouts. Library and Schedules show station artwork and keep playback controls in the same place. On Hyprland, retiling and closing preserves the last floating size.
- Radio releases the previous layout when you switch sizes. The compact waveform keeps short peaks visible and shows seek previews beside the pointer. High contrast adds shade beneath labels over bright skylines.
- Library groups recording tools together. Open **File actions** on a saved recording or clip to rename it, show it in its folder or remove it.

- Buttons, filters and menus keep their outlines in narrow windows and on scaled displays. Game day and the main tabs share keyboard focus and reduced-motion feedback.
- Following groups game actions and removes the empty calendar until you follow a team, league or game. Empty Standings and Library views leave more of the scene visible.
- Radio centers the station name under its artwork. Switching between the desktop and compact players builds fewer controls, and live MP3 playback allocates less memory per frame.

- Choose teams, find a station or browse scores on your first visit. Following now starts without preselected teams.
- Scoreboards adapt to a single pinned game or a busy slate. Compact radio keeps the tabs, station and controls together in a large tile.
- The player identifies a recording even when you’re listening to another station. Library distinguishes paused playback from a stopped recording and keeps bookmark actions in reach.
- Compatible MP3 streams start with less waiting. Station lists use smaller artwork previews and keep keyboard focus in search when the last match disappears.

- Switch faster between Following and Scores. Larger scoreboards, station lists, standings and recordings reuse rows as you scroll.
- Matchups, TV listings and station names have more space in smaller windows. Glass panels follow the skyline as it fades between cities.
- Library keeps its controls in place while connecting and makes recovery actions easier to find. Settings adapts to the entries available on this device.

- Use **F6** to reach the current tab and **Ctrl+Tab** to cycle sections in either layout. Keyboard focus follows playback controls between the full and compact players.
- Scores and clocks hold steady as digits change. Toolbar and player icons stay sharper on scaled displays. Focus, reduced motion and high contrast skip the tab fade.

- Following puts start times and live situations above the matchup. Scores pairs each team with its points in Grid and keeps filters within reach in narrower windows.
- Navigate standings with the arrow keys and jump from a team’s summary to recent results or its next scheduled game.
- Compare pregame records and recent results side by side. Follow scoring plays in Details or Game day and keep your place as new plays arrive.

- Compare home and away radio feeds by team and station. Listen, Retry and regional restrictions appear together.
- Preview a position on the timeline before releasing to seek. Quick 30-second skips now add up even while the player is catching up with earlier commands.
- See when playback is paused or behind live across Radio, the dock and both compact layouts. Library tabs stay in place while the recorder connects.
- Speed up skyline changes while preserving the colors of all six background treatments.

- Listen directly from Following and Scores, or press **Shift+Enter** on a game. Return to a linked stream without losing the rewind buffer. Use **Has radio** to filter the board.

- Keep your place across tabs and compact mode. Escape returns from the daily agenda and recording reliability to their parent screens.
- Find live games at a glance, reset empty score or station searches and open Radio from the dock with the keyboard.
- Reach unfinished, active and upcoming recordings from the top of Library. Expand recording details to inspect timing and files.
- Refined the shared controls, focus rings, artwork transitions and both compact player sizes. Reduced background playback updates and reused rewind buffers.

- Find a station by team name or code. Open station details for current games, usual teams, regional limits and a silent stream check.
- Choose from 121 stations with local artwork across 50 skyline scenes. The directory includes usual stations for all NFL and MLB teams, 29 NHL teams and 28 NBA teams. Online game availability varies.
- See why a game has no matching station and browse other stations without starting playback.
- See how early a scheduled recording ended separately from gaps between parts.
- Added alternate broadcasts for Minnesota and Georgetown, along with new college and professional radio assignments.

- Jump to timed scoring plays and chapters in saved games. Adjust for radio delay or open a clip around a play. Protected games keep their events hidden.
- Press **B** while listening to a recording to bookmark the current position, even before the recording finishes.
- Give wider team abbreviations more room in Radio’s **On air now** strip.

- Find games under **On air now** in Radio or filter Scores with **Listen**. Switch between pinned broadcasts in either player with Ctrl+Shift+P.
- Check the source of a station match and review alternatives when a paired feed is blocked or carrying another program.
- Added WGN, ESPN Los Angeles, WTMJ, WBAL and 98 Rock. Game listings now cover the Rams, Ravens and additional college basketball matchups.

- Switch Scores between List and Grid. Pin games across leagues and keep a separate scoreboard alongside compact radio.
- Scorecards show live situations when available and offer broadcast, recording and playback actions. Close-game alerts now use sport-specific margins and game progress.
- Filter standings to favorites and see recent form, upcoming opponents and relevant recordings on team pages.

- Start or resume a recorded broadcast from Game day or Details. Library can filter known matchups by team and league.
- Team recording now checks seven local dates. Optionally protect new team bookings from spoilers.
- Following surfaces active recordings, unfinished shows and upcoming games. In-app recording alerts open the relevant recording or Reliability.
- Mark recordings to keep and review older played shows. Cleanup is off by default and asks before deleting each recording.

- Review the next game and recording from Following. The seven-day agenda includes recurring shows and links to individual airings.
- Use **Library → Week ahead** to check slot conflicts and storage estimates, skip one airing or restore it before recording starts.
- Review a saved game’s time, broadcast or postponement from Schedules. Confirm changes without retuning the player.

- Open Following alongside compact radio with **Ctrl+Shift+N**. Return to a matchup after checking a team or alternate feed.
- Confirm the recording before stopping it. Reliability distinguishes stopped shows from capture failures, identifies Stop requests from Library and the compact player, and shows the next weekly airing.
- The compact player leaves more space between the station, presets and controls.
- Broadcast feedback stays open when the listing for the same station refreshes. Rutgers and Maryland get radio suggestions for football and men’s basketball. Raptors games can use a dated TSN or Sportsnet listing.
- Game radio adds usual stations for Miami, Colorado and Georgetown and checks four more NFL club schedules. Listings can offer multiple matching stations.
- Baltimore, Charlotte and Kansas City bring the skyline collection to 30 markets.
- Portable builds with a trusted update channel recheck the download folder before opening it.
- Extra scores windows can show Following with their own date and filters.
- Windows can use available media keys in the background. macOS adds remote playback controls and Now Playing. Recording and clip titles stay private.
- Settings search distinguishes profile backups from the recording library.
- Move a favorite team with Ctrl+Up or Ctrl+Down. The same team stays focused.
- Five new stations bring the directory to 70. Team radio now covers the Twins, Marlins, Texans, Warriors and Florida Panthers. Actual online programming varies.
- Eight more venues use their local skyline. Score errors explain retry timing, and R retries a disconnected station while preserving buffered playback.
- Library shows recorder status, the next scheduled capture, recent results and storage use. Open a result to inspect the recording.
- Settings → Profile backups keeps up to eight local copies and lets you preview changes before restoring. Recordings and recording rules stay in place.
- Run silent station checks for favorites or retry stations with issues. Custom streams stay private.
- Paused playback refreshes the waveform once a second to reduce CPU usage.
- Settings → App updates shows the installed version and source revision. Include both when reporting a problem. The same information appears in diagnostics and the output of `a-sports-app --version`.
- Development builds carry a `-dev` suffix. A source archive without revision information shows `unknown`.
- Update checks require a trusted channel. The default build ships without a trusted update key. Keep using your existing installation method.

## 0.1.0 — private builds

The original development line combined live scores, team radio, recording schedules and desktop playback controls. These builds shared one version number across multiple revisions.
