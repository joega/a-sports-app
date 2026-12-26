# Audio helper

By default the helper decodes an original 64-second instrumental loop,
[`ballpark.mp3`](ballpark.mp3), embedded at build time. This mode stays offline. The sample
was synthesized from chords, bass, melody and percussion for this preview.
The CMake build needs no separate codec installation or music file at runtime.

With `--live`, the helper starts idle and opens listening streams on Tune.
With a library, scheduled captures can start independently of listening.
The [station catalog](stations.json) includes Yakker’s 37 original stations and 14 additional broadcasters. The player also accepts custom HTTP(S) streams.
Programming and geographical availability depend on the broadcaster.
Only custom URLs cross the private input pipe. Replies omit URLs and PCM audio.

With `--check-station`, send one JSON object of at most 8192 bytes and close
stdin. For example, `{"stationId":"weei-fm"}` checks a catalog entry.
Custom IDs require a `streamUrl` in the same object. The helper returns one
line such as `{"stationId":"weei-fm","status":"ok"}` and exits. It opens no
audio output, rewind buffer or recording library. The seven-second deadline
includes reading stdin. The check reads up to 12 MiB of audio and playlist
bodies across at most 16 resource fetches, following the usual redirect policy.
`ok` requires decoded samples. Other results are `timeout`, `restricted`
(HTTP 401, 403 or 451), `unavailable` (other HTTP or network failures),
`unsupported` (no decodable audio) and `invalid` (bad request).
The check omits URLs, metadata and raw errors from its response.

Use Go 1.24 or newer with cgo enabled and a native C compiler, including
MinGW-w64 GCC on Windows. The main CMake build links Opus 1.5.2
and libopusenc 0.2.1 statically and places the helper beside the Qt executable.

For standalone development from this directory, install libopus and
libopusenc development headers and libraries. The following shell commands use
`pkg-config` to locate the headers and libraries. A dynamically linked standalone
build also needs the matching shared library at runtime.

```sh
export CGO_ENABLED=1
export CGO_CFLAGS="-O2 -g $(pkg-config --cflags opus libopusenc)"
export CGO_LDFLAGS="$(pkg-config --libs-only-L opus libopusenc)"
go build -mod=readonly -o a-sports-audio .
go test -mod=readonly ./...
```

In sample mode the device opens on Play and closes on Pause, Stop, Quit and input EOF.
Linux uses PulseAudio or ALSA, Windows uses WASAPI, DirectSound or WinMM, and
macOS uses Core Audio. Device errors leave the picker available. The explicit
`--null-output` option sends the same decoded audio to miniaudio's silent
backend for tests. It verifies callback timing and state without proving
audible output. The sample loops automatically.

## Pipe protocol v1

The parent writes one UTF-8 JSON object per line to standard input. Replies
and progress events use standard output. Diagnostics use standard error.
Limit requests and regular audio replies to 65,536 bytes including the newline.
The Qt bridge allows up to 32 MiB per reply for a library session. Oversized input
terminates the helper. Each process starts with a fresh ID sequence.

```json
{"v":1,"id":1,"op":"hello"}
{"v":1,"id":2,"op":"play"}
{"v":1,"id":3,"op":"pause"}
{"v":1,"id":4,"op":"seek","positionMs":30000}
{"v":1,"id":5,"op":"volume","volume":0.4}
{"v":1,"id":6,"op":"stop"}
{"v":1,"id":7,"op":"quit"}
```

Begin with `hello`. IDs are increasing positive integers up to 2⁵³ − 1.
A repeated `hello` requests another snapshot. Play resumes at the cursor.
Seek accepts integer milliseconds from zero through the duration, clamping
the end to the last playable frame. Volume is a linear gain from zero to one.
Stop resets the playhead. Quit acknowledges before exiting.

Every reply includes the current snapshot. Responses echo the request ID.
During playback, unsolicited snapshots use ID zero about every 100 ms.
A live client can include an optional boolean `background` on `hello` to
request routine updates every 200 ms when visible or one second when hidden.
Steady **Live only** playback has no playhead to animate and sends one
routine update per second even when visible. Pause starts a temporary
timeline and restores the regular waveform cadence immediately.
Visible saved playback and clip previews keep the 100 ms cadence. Commands,
transport changes, device events and recorder updates bypass this limit.
With `background: true`, clients can also request `deferPeaks: true`.
Unsolicited snapshots then carry `peaksDeferred: true` and `peaks: null`.
The timeline keeps advancing. All command replies include full peaks,
including the `hello` that switches back to foreground updates.
A malformed request without a usable ID can also produce an ID-zero error.

| Field | Meaning |
| --- | --- |
| `v`, `id`, `ok` | Protocol version, ID and boolean success |
| `error` | Present on failure, for diagnostics |
| `playing` | Whether the output device is active |
| `positionMs`, `durationMs` | Playback cursor and decoded length, in milliseconds |
| `volume` | Current output gain |
| `peaks` | 192 normalized absolute peaks across the complete decoded loop, before volume scaling |

The Go process owns all PCM data. The audio callback advances the cursor.
No desktop clock synthesizes the playback state. Losing the sample device
pauses the loop at its current position. Choose an output and press Play.

## Playback outputs

In sample and live sessions send `{"v":1,"id":2,"op":"outputs"}` after
`hello`. Use the returned ID in `{"v":1,"id":3,"op":"output","outputId":"silent"}`
for the silent test backend. An explicit empty string selects System default.
The helper accepts only the latest discovered IDs or the default and keeps
the selection in memory across tunes. It starts on System default each time.

Output commands and changes include an optional `output` object. Keep the
previous state when this object is absent. During discovery or a live switch
`busy` can be true. Wait for a later snapshot, including ID-zero updates
while idle, before making another choice.

```json
{"devices":[{"id":"silent","name":"Silent test output"}],"selected":"silent","busy":false,"error":""}
```

Discovery uses a separate context. The list excludes System default and
contains up to 32 outputs. Display names are limited to 128 UTF-8 bytes.
Native IDs stay in the helper. A new context resolves the opaque ID again
before opening the device. The selected ID can be missing after a disconnect.
The picker refreshes on open or request. A failed active switch tries the
previous route and reports a nonfatal `output.error`. Live playback retries
a stopped or stalled native output through the existing supervisor. The OS can
also reroute a running stream independently. The recorder never needs a
playback device.

### Saved outputs and live radio delay

In live mode the desktop stores up to 12 `rememberedOutputs` entries
with `id`, `name`, `delayMs` and an optional AirPlay `paired` flag. Only
`defaultDelayMs` applies at startup. Reconnect requests a new scan for the
matching provider and waits for a successful result containing the exact
ID. A cached row or display name alone is insufficient.

Send `delayMs` with `output` to apply a new route's delay. To change the
current route in place, send a matching ID and an integer number of
milliseconds between 0 and 30000 in steps of 100.

```json
{"v":1,"id":4,"op":"syncDelay","outputId":"","delayMs":1200}
```

The live player holds the cursor and outputs silence while adding delay.
Snapshots report `syncing: true` during the hold. A reduction advances only
through the added delay. While paused, the cursor stays put until resume.
Seeking and Go Live respect the delayed edge, even with rewind disabled.
Recording, preview and saved playback bypass the delay. The Linux
[private output test](../tests/output_linux.py) checks a live hold and
route changes on two virtual sinks using a loopback station.

## Google Cast

Live mode supports an explicit `castOutputs` request. It browses
`_googlecast._tcp.local.` for 1.8 seconds on multicast-capable private
IPv4 interfaces. The helper combines up to 16 Cast receivers with local
outputs under the existing 32-row limit. Choose the returned `cast-` ID
through `output`. Ordinary `outputs` requests refresh local devices only.
Sample, silent, recorder and migration sessions never browse the LAN.
Receiver addresses stay in the helper. Only explicitly remembered names
and opaque IDs go into the profile.

The [Cast V2 sender](internal/cast/session.go) launches the Default Media
Receiver and loads a single live Ogg Opus stream. The [encoder](cast.go)
pulls the same 48 kHz stereo player output as a local device, including
volume, mute, rewind, saved playback and clip previews. It uses 20 ms
blocks at 128 kb/s. The receiver sees a generic app title. It receives
neither station URLs nor recording paths. The desktop controls the timeline.
Use the app for transport controls. Receiver buffering adds delay, and
external controls do not synchronize back to the desktop.

Use trusted networks only. Discovery trusts local announcements. The TLS
control channel accepts the receiver's self-signed certificate without
verifying its identity. Audio is plain HTTP on TCP 24783 on the
interface facing the selected receiver. A fresh random URL and a source
address check restrict access. The [relay](internal/relay/relay.go) accepts
one streaming GET, plus probes, and closes when the session ends. The
sender waits for the GET and a playing status before confirming a switch.
Failure during an active switch tries the previous route. Remote stop or
takeover leaves the helper waiting for an explicit output choice.

The regular suite uses a loopback TLS receiver and a separate game fixture
with the real encoder. For opt-in discovery without launching media, run
`SPORTS_CHECK_CAST=1 go test -count=1 -v ./internal/cast` here. With a
receiver present, the repo-root command below checks both picker sizes
with a temporary profile. Captures can contain household device names.

```sh
SPORTS_CHECK_CAST=1 SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ./build/live_audio_tests castDiscovery
```

## Sonos

In live mode, `{"v":1,"id":2,"op":"sonosOutputs"}` starts a bounded
[SSDP and Bonjour search](internal/sonos/discovery.go) for ZonePlayer
and `_sonos._tcp.local.` services on private IPv4 interfaces. The helper
queries the advertising peer on port 1400 for its group topology. Only
visible coordinators appear, each with its room and grouped room names.
A paired sub or surround speaker stays part of the room. Device addresses
remain in the helper. The picker keeps up to 16 results per network service
within its 32-row limit, reserving space for local devices. A native refresh
doesn't search either network service.

Selecting a `sonos-` ID through `output` uses the [local Sonos
transport](internal/sonos/session.go). Before replacing the source, the
helper verifies that the coordinator and visible group still match. It
leaves group membership, speaker volume and mute untouched. The
[MP3 encoder](sonos_stream.go) sends rendered stereo audio in 24 ms
frames at 48 kHz and 128 kb/s. The app slider adjusts the mix before
encoding. Receiver buffering adds delay to playback and changes.

The coordinator gets a unique `x-rincon-mp3radio` URL. It may open a
short GET to recognize the format before starting its radio GET. The
[relay](internal/relay/relay.go) answers the probe with four silent MP3
frames. Only one request can consume player audio. The helper confirms
the stream request and a playing state, polls the source, and checks the
session URL immediately before Stop. Checking and stopping are separate
requests, so a simultaneous source change can still race teardown.
A takeover ends the session. Choose an output explicitly to resume.

Use a trusted local network. Both control and audio use plain HTTP.
Discovery and volume control can work even if audio is blocked. The
speaker must be able to connect **to the computer on TCP 24783**. The
listener exists only during a network session, binds to the local
interface facing the receiver and checks its source address and the
random path. If a firewall blocks it, limit the exception to the speaker's
address and the computer's LAN interface. An address change can invalidate
the rule. The app does not change firewall settings.

The default tests simulate the receiver, including format probes, failed
starts, takeover and disconnects. To check discovery and group identity
without issuing any playback commands, run
`SPORTS_CHECK_SONOS=1 go test -count=1 -v ./internal/sonos` here.
To check both picker sizes from the repository root with a temporary
profile and at least one Sonos room available, run

```sh
SPORTS_CHECK_SONOS=1 SPORTS_TEST_HELPER="$PWD/build/a-sports-audio" \
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ./build/live_audio_tests sonosDiscovery
```

## AirPlay

**Setup.** The desktop build includes discovery and the [sender adapter](internal/airplay/sender.py).
Pairing and streaming use an optional private Python environment with
[pyatv 0.18.0](https://pyatv.dev/documentation/supported_features/).
From the repository root, run `python3 bin/setup-airplay` once for the Linux
development build. The [setup script](../bin/setup-airplay) uses Python's
venv module and uv or pip. It installs into `build/airplay`. Normal builds
and launches never download Python packages. Rerun the script to add
`keyring==25.6.0` to an existing sender environment. Use `--without-keyring`
to skip installing that dependency.

By default the helper looks for `airplay/bin/python` beside itself, or
`airplay/Scripts/python.exe` on Windows. For an installed app, a signed
Mac bundle or a build with a separate runtime directory, pass
`--directory PATH` to the setup script and set `SPORTS_AIRPLAY_PYTHON`
to the absolute interpreter path it prints before launching. Use a
directory you own. Python and pyatv are separate from desktop packages.

**Connection.** In live mode, `airplayOutputs` performs one Bonjour browse
for `_raop._tcp.local.` on private IPv4 interfaces. The app lists audio
receivers, so a device advertising only screen mirroring may be absent.
No pairing prompt or audio session starts during discovery. The selected
`airplay-` ID must be in the current list. Only the helper knows the address.
An idle selection verifies access without opening a playback session.

If the receiver requires verification, `output.pairing` contains its ID
while the previous route stays selected. Reply with `pairAirplay`, that
`outputId` and a four-digit string in `pin`, or an empty string to cancel.
The verification has a 90-second deadline. A receiver that requests
verification only at playback can require a second selection. The helper
uses private pipes and keeps credentials in memory per receiver and
endpoint. It never writes them to the profile. The [Apple TV settings](https://support.apple.com/en-us/102324)
can require fresh verification. A fixed AirPlay password or Home-only
access is outside the scope of this picker.

**Optional persistence.** The helper reports `output.paired` when it has
session credentials for the selected output. Send `rememberAirplay` with
that `outputId` to save them. An explicit saved reconnect sends `stored: true`
with `output` to request a lookup. Send `forgetAirplay` with the ID and
`stored: true` to delete a possible vault entry even when the receiver is
offline. Omit the flag for session-only cleanup. The asynchronous result
in `output.storage` contains only `id`, `forget` and `ok`. A failed delete
leaves the shortcut available for another attempt.

The adapter selects Linux Secret Service, macOS Keychain or Windows
Credential Manager directly. There is no plaintext fallback. Neither the
pairing code nor credentials go into the profile. On Linux with
`gnome-keyring-daemon` installed, run the following from the repository
root to test the adapter with a temporary login keyring on a private bus.

```sh
python3 tests/airplay_keyring_linux.py build/airplay/bin/python
```

The shared 48 kHz mix is converted to network-order 44.1 kHz stereo PCM.
The pinned pyatv stream client handles transport and authentication.
Playback starts after the receiver accepts setup. The app applies gain
before sending audio and sends no hardware volume commands. AirPlay uses
direct control, timing and audio connections, with no Cast/Sonos HTTP
relay. Use a trusted network and check receiver volume before testing.
Receiver support varies, especially for AirPlay 2-only devices. A successful
discovery or pairing cannot guarantee playback.

**Tests.** From this directory, run the following with the Linux development
environment installed. The receiver and PIN request tests use loopback only.
Without the environment the regular suite still tests simulated pairing,
route changes, playback, failure handling and discovery parsing.

```sh
SPORTS_AIRPLAY_PYTHON="$PWD/../build/airplay/bin/python" go test -race -count=1 ./internal/airplay
```

For a separate discovery-only check, use `SPORTS_CHECK_AIRPLAY=1 go test
-count=1 -v -run TestDiscoverAirPlayLAN ./internal/airplay`. The Qt
`live_audio_tests airplayDiscovery` check takes the same opt-in flag and
`SPORTS_TEST_HELPER` pointing to the built helper. Neither selects a receiver.

## Live mode

Use the same version, handshake, volume, pause, play, seek, stop and quit
messages. To start listening after hello, tune with an increasing positive
generation. Retry a failed initial tune with a fresh generation. For an
established station, `retryStream` takes the current generation and reuses
the stream state and buffer.

```json
{"v":1,"id":2,"op":"tune","stationId":"weei-fm","generation":1}
{"v":1,"id":3,"op":"live"}
{"v":1,"id":4,"op":"tune","stationId":"wbz-fm","generation":2}
{"v":1,"id":5,"op":"rewind","rewindMinutes":15}
{"v":1,"id":6,"op":"tune","stationId":"custom-one","streamUrl":"https://example.org/live","generation":3}
```

A live snapshot sets `stationUnavailable` to true only when startup stream
retries are exhausted. Local rewind and device failures omit the field.

Every live snapshot adds `generation` (initially zero), `stationId` and
`state`, plus `rewindMinutes` and `metadata`. Metadata is the broadcaster’s
current ICY StreamTitle, even when listening behind live. It can be empty
and is limited to 256 Unicode code points. Treat it as plain text.
Only IDs matching `^custom-[a-z0-9-]{1,64}$` accept a stream URL. The URL
must be HTTP(S), at most 2048 bytes, without credentials or a fragment.

Stop returns to `idle`, clears the station and keeps the last
generation. A tune cancels and joins its predecessor before starting a
fresh receiver. Discard older snapshots while a retune is pending.

- `connecting` waits for a response. `buffering` waits for decoded audio.
  The device starts after 250 ms of audio has arrived.
- `playing` means the device has audio to consume. Muting sets volume to
  zero. `paused` holds the cursor while the station continues to buffer.
- `interrupted` indicates a connection gap. Buffered audio can continue
  playing. Established stations retry up to eight times with Yakker’s
  capped backoff, preserving a paused cursor. The retry budget resets after
  five seconds of decoded audio. A new tune that cannot start after four
  attempts reports `error` with a message and keeps the pipe open for Retry.
- `recovering` indicates that the device supervisor is reopening a stopped
  or stalled output. The station, rewind history and volume survive driver
  changes. The `ok` field reports command success independently of playback.

The `rewind` command selects a 5, 15 or 30 minute window (default 30).
Resizing preserves the station and any retained part of the timeline.
The sparse physical ring has a 30-minute ceiling regardless of window size.
With zero minutes, live playback skips encoding when the PCM tail holds
all unheard audio. Pause opens temporary history from the cursor for up
to 15 minutes. Go Live discards this temporary timeline. Sessions started
in live-only mode keep any temporary history in bounded memory.

Stopping a live stream closes the receiver and its history immediately.
After five quiet seconds the command loop asks Go to return unused pages
to the OS once. The next tune cancels the pending request. No collection
is scheduled by Pause, Go live, a repeated idle Stop or an ordinary
station change. The helper skips the request during recording, export,
preview, frozen edits and saved playback. This does not trim the separate
login recorder or change the size of the rewind window.

`TestLiveOnlyAACContinuity` checks 12 seconds of continuous AAC by default.
Use `A_SPORTS_APP_LIVE_SOAK=1 go test -count=1 -v -run '^TestLiveOnlyAACContinuity$' .`
to check six hours on an accelerated sample clock. It compares both stereo
channels from the converter with the rendered samples, including PCM ring
wraps. It uses a local tone and does not measure network or speaker dropouts.
The long run then exercises a 902-second pause, checks the oldest retained
audio in the 900-second window and releases the temporary pages on Go live.

For a wall-clock trial use a Go test environment with the native audio
dependencies available. Run from this directory with a test timeout longer
than the selected duration (1 minute to 12 hours).

```sh
A_SPORTS_APP_RADIO_SOAK=4m go test -count=1 -v -timeout 6m -run '^TestRadioEndurance$' .
```

The test directs the WBZ-FM entry to a local paced AAC fixture and uses the
null device. It drops the connection during playback and again during a
ten-second pause, resumes the buffered audio, returns to live and stops.
Like Yakker's desktop endurance test it checks decoded and rendered frames
separately. The log includes elapsed, received and rendered time, queued
delay and connection count. Expect three connections in total. Five seconds
without progress outside an intentional pause fails the run. A short dropout
can still pass this guard. No external stream or physical speaker is tested.

Duration covers at most 30 minutes of stereo 48 kHz audio. Position and
seek targets are relative to the oldest retained frame. Pause can only
hold audio until it ages out. Delay equals duration minus position.
`live` resumes 125 ms behind the newest decoded frame, or at the beginning
of a shorter buffer. Network bursts may temporarily empty the buffer.
The 192 waveform bins summarize the retained audio before gain.

The rewind ring uses a private temporary file under the app’s cache
directory, unlinked immediately on Unix and deleted on close on Windows.
The two most recent seconds play directly from the original PCM. For older
audio, the helper stores 20 ms Opus packets at a constant 128 kbit/s in
5.12-second pages. The file grows to about 29 MB, including the extra
space for wraps and decoder preroll. The reader prefetches pages outside
the audio callback and verifies each checksum. A cold seek can produce
brief silence while the requested page loads. The cursor stays at the
requested frame until playback resumes. Storage failures fall back to
bounded RAM. A corrupt required page discards history and returns playback
to the live edge.

## DVR sessions

The live app supplies `--library <absolute directory>` when it owns a profile.
The local recorder normally takes the single-writer lock and starts the scheduler.
On Linux, a private `login-recorder.enabled` marker directs the live helper
to connect to the owner over a same-user Unix socket. An unreachable owner
leaves the library unavailable until reconnection. A malformed marker blocks
local takeover. Neither case starts another scheduler.
The manager owns a versioned, atomically replaced index and uses embedded
time zone data. A busy or damaged library reports its own error so listening
can continue. Never open an existing Yakker library with `--library`.

A hello or library change includes `library` with settings, revision, schedules,
recordings, clips, space use and active count. During recording, the helper also
refreshes file sizes every three seconds. The app sends `op: "dvr"` and a nested
`dvr` object with an action and its fields. Use the revision returned by the
last review for a schedule write. For example, after hello with revision 1:

```json
{"v":1,"id":2,"op":"dvr","dvr":{"action":"record","revision":1,"durationMinutes":60,"schedule":{"stationId":"weei-fm","stationName":"WEEI 93.7","label":"Postgame"}}}
```

Check `result.action` and `result.error` independently of transport health.
An export acknowledges submission first, then returns the result on a progress
frame. The [command handler](dvr.go) and [playback and cut logic](library.go)
define the supported fields. The helper strips stream addresses from snapshots.
Stored schedules include stream addresses in the private on-disk index.

Use `extendRecord` with an active recording ID, revision and
`durationMinutes` of 15 or 30. Game schedules can opt in with `autoExtend`
and a league-qualified `gameId` or team booking identifier. The desktop
sends `gameStatus` with the captured game and recording IDs, revision,
`gameState` and the provider observation timestamp in `observedAt`.
The recorder validates the observation and owns the deadline.

For an active row with positive `growingFrames`, use `playGrowing` with
the recording ID and optional `positionMs`. The independent reader follows
complete Opus pages at 48 kHz. The row stays unavailable for editing until
publication. The player keeps the normal saved recording identity through
publication and checks progress against the latest readable duration.

For multi-part recordings the desktop helper derives `showPart` (one-based
playback order) and a shared `showResumeId`, `showResumePosition` (seconds,
default zero) and `showResumeState` (`play`, `resume` or `replay`) on each
row with the same `showId`. No playable part means no target. Pass the
target ID to `playSaved` with `kind: "recording"` and an explicit
`positionMs`, including zero to override an old file position. The
[selection logic](internal/recording/shows.go) uses existing per-file
progress and leaves the recorder index and login service protocol unchanged.

The [login controller](internal/recording/login_linux.go) handles `enableLogin`,
`retryLogin` and `disableLogin`. A confirmed opt-in installs a private copy of
the helper and a systemd user unit for this library. The unit invokes
`--recorder --library <absolute directory>` without opening a playback device.
Use `library.loginEnabled` to identify the intended owner and
`library.available` to check access. A client disconnect leaves the service
running. Switching owners requires an idle recorder. The live helper also
checks saved playback and clip work before handing off.

`recorderOptions` takes the complete `options` object with `sleepProtection`,
`notifyStarts` and `notifyOutcomes`. These preferences live outside the
recording index. All default to false. Check `schedulerReadiness`,
`sleepProtection` and `notifications` on the library for current status.

`metadataBackup` rotates local snapshots. `metadataExport` takes a new absolute
`path`. Pass a snapshot `id` or an absolute file `path` to `metadataPreview`.
After confirmation, pass the returned `library.metadata.preview.token` to
`metadataRestore` within five minutes. The recorder rechecks the source, index,
audio and pending work before replacing settings and schedules, pausing all
restored schedules and preserving current recordings, clips and annotations
when the index is readable. A damaged index can only recover backed-up entries.

`playSaved` switches the primary source. `stopRecord` ends one capture by ID,
while transport `stop` only ends playback. A preview temporarily takes over
the renderer without advancing the underlying source. Selection times are
milliseconds relative to frozen audio. The freeze result includes `sourceStart`
in seconds, normalized overview peaks and a numeric `detail` array of up to
12,000 peaks (0–255 at roughly 10 ms per bin). A preview reports `previewMs`
relative to the selected start. Send `loop: true` for continuous preview
until `endPreview` or `release`. One-shot preview remains the default.
The loop caches a single selection, bounded by the two-minute freeze limit.

On export the helper decodes the new Opus file before publishing it without
replacement. For recording clips, `sourceRecordingId` identifies the part
and `sourceStart` includes the trim offset. Play original uses `playSaved`
with that ID and the start converted to milliseconds, independent of speed
or resume position. The store resolves the current verified path on open.

## Offline library import

The app's [import workflow](../USER_GUIDE.md#import-from-sportray-and-yakker)
starts the bundled helper with `--migration` for one JSON request on stdin.
This path reads Yakker's split or combined indexes without opening an audio
device, acquiring the legacy recorder lock or running the scheduler.
`preview` reports counts, conflicting IDs, unavailable media, space and a
source digest. `stage` checks the digest, makes independent backup and working
copies, rewrites paths and pauses schedules. `verify` reopens the copied
index and checks media and backup contents. Recorder cursor checkpoints
alone don't invalidate a review. Use the app's command line for migration
so profile validation, selection, backup checks and rollback stay together.

## Optional Linux field check

From the repository root, `python3 tests/field_recorder.py build/a-sports-audio --station wbns-fm`
uses a real network stream. Choose a bundled station ID. Run this while signed
in with a systemd user manager. The check takes about two minutes. It starts
a transient user service with a private library and schedules a one-minute
weekly show with ten seconds of pre-roll and five seconds of post-roll.

The client exits before capture. After the service finishes recording, the
check verifies the next weekly start, file size, captured interval, resume
after reopening and silent playback to the end. It allows a partial status
only when the station connected during pre-roll. The temporary service has a
200-second lifetime limit. Normal cleanup stops it and removes the library.
This does not enable a login service, verify a fresh login or test what
program the station carried.

## Offline tests

Run `ctest --test-dir build -R '^recorder_recovery$' --output-on-failure`
to interrupt a scheduled recording twice, remove the middle file from its
temporary library and check resume, pause and replay through the Qt client.
The migration test uses the same first restart with both files intact.

From the repository root, run `bin/soak-dvr --hours 8` after building. It
uses two locally paced MP3 streams, a temporary library, silent output and
the actual helper. It watches live continuity, recording growth and duplicate
jobs, checks all Ogg pages and reopens the recording through the end.
Linux additionally samples resident memory and CPU.

Use `bin/soak-dvr --disconnect --seconds 600` for a ten-minute recovery
run. The loopback station used for listening drops its first connection
after three seconds. The separate station being recorded drops its first
connection after nine seconds. The check expects one reconnect per stream,
an unchanged live station and rewind history, and a linked continuation
with the original capture deadline. It compares saved bytes and Ogg page
timing on both files, then plays across the join and seeks near each end.
Whole minutes finish automatically. Shorter smoke runs use Stop recording.
The reported shortfall includes reconnect time and encoder boundaries.
The recorder cannot reconstruct that missing audio.

On Linux, CTest also runs the installed recorder binary with temporary
replacements for `systemctl`, `systemd-inhibit` and `notify-send`. For the
longer check, schedule the loopback station at a real minute boundary and
close the client before it starts. Run from the repository root.

```sh
python3 -B tests/login_recorder.py build/a-sports-audio audio/ballpark.mp3 --after-quit
```

The test waits for a connection and a private start notice before launching
another client. It checks sleep lock release, the outcome notice and the
saved recording after returning to local ownership. No desktop service or
real station is needed.

The Go suite uses loopback HTTP servers and silent output. It exercises
direct MP3, ADTS AAC, HLS master and media playlists with packed audio and
MPEG-TS AAC, interruption, cancellation and device stop. Rewind tests
compare disk playback with an in-memory reference after cold seeks and
wraps, check Opus alignment against a generated tone, and exercise failed
writes, short reads, checksum failures and recycled page slots.
Encrypted HLS, byte ranges and initialization maps are unsupported.
For local integration tests, `A_SPORTS_APP_WEEI_URL` and
`A_SPORTS_APP_WBZ_URL` accept HTTP URLs with loopback IP literals.
The tests need no internet access once Go modules are available.

For an accelerated test of the full 30-minute ring, use the same standalone
cgo settings above and run the following command. It encodes a generated
stereo signal twice, wraps the physical file and compares every retained
packet, the PCM tail, waveform and selected playback samples with the
independent in-memory copy. Set `A_SPORTS_APP_DISK_SOAK=12` for Yakker’s
six-hour equivalent. The second command measures allocations for waveform
aggregation and the live render callback.

```sh
A_SPORTS_APP_DISK_SOAK=1 go test -mod=readonly -count=1 -v -run TestDiskFullRingSoak .
go test -mod=readonly -run '^$' -bench 'Benchmark(FullWaveform|RenderLive)' -benchmem .
```

To measure helper work during background listening, run

```sh
go test -mod=readonly -run '^$' -bench 'Benchmark(BackgroundProgress|BackgroundDeferred|DiskStartup)$' -benchmem -benchtime=400ms -count=5 .
```

Each background iteration checks ten routine DVR updates with 30 minutes of
history. `BackgroundProgress` prepares one waveform. `BackgroundDeferred`
skips that scan as the hidden player does. Both exclude decoding and JSON encoding.
Disk startup measures creating and closing the disk ring before the first
packet or cold seek. The producer writes completed pages directly. Read-ahead
allocates a page on demand and swaps it with the evicted cache page after
verification. The benchmark reports Go allocations, which can differ from
resident memory.

The short synthetic tone fixtures can be regenerated with FFmpeg.

```sh
ffmpeg -f lavfi -i sine=frequency=523:duration=0.6 -ar 44100 -ac 1 -c:a aac -b:a 48k -f adts testdata/tone.aac
ffmpeg -i testdata/tone.aac -c:a copy -f mpegts testdata/tone.ts
```

## Dependencies

- [Shine MP3](licenses/shine-mp3.txt) v0.2.0, GNU Library GPL v2, encodes
  Sonos radio audio. The helper links the [Go port](https://github.com/braheezy/shine-mp3/tree/v0.2.0)
  directly. To relink a modified copy, run
  `go mod edit -replace=github.com/braheezy/shine-mp3=/absolute/path/to/shine-mp3`
  here and rerun `bin/build` from the repository root. Remove the override
  with `go mod edit -dropreplace=github.com/braheezy/shine-mp3` here.
- [go-mp3](licenses/go-mp3.txt) v0.3.4, copyright 2017 Hajime Hoshi,
  Apache License 2.0, decodes the embedded MP3 into stereo signed PCM.
- [malgo](licenses/malgo.txt) v0.11.24, public domain, provides native device
  access. Its bundled miniaudio uses the public domain license option.
  This pin matches Yakker's Go player. Recheck the null backend enum against
  the bundled miniaudio header before changing it.
- [Yakker](licenses/yakker.txt) `d1449dbd6445569eb59a8f4766334d665d8db96d`,
  MIT. Adapted station addresses, stream transport, reconnect logic, frame
  decoders, rate conversion, disk pages, private rewind files, waveform
  and output monitoring from `stations.json` and `tools/go-player`.
  The recording manager, scheduler, recovery, saved playback, tempo
  processing, clip encoder and their tests also come from this revision.
  No sibling checkout is needed.
- [Opus](licenses/opus.txt) 1.5.2, BSD, encodes and decodes rewind audio.
- [libopusenc](licenses/opusenc.txt) 0.2.1, BSD, writes recordings and clips.
- Live MP3 uses the dr_mp3 implementation already linked by malgo.
  [mp3.h](mp3.h) contains its frame declarations from the same pinned
  miniaudio header. Refresh the declarations and verify the ABI on upgrades.
- [aac](licenses/aac.txt) v0.2.1, MIT, decodes ADTS audio in Go.
- [m3u8](licenses/m3u8.txt) v0.12.1, BSD, handles playlists.
- [go-astits](licenses/go-astits.txt) v1.13.0 and
  [go-astikit](licenses/go-astikit.txt) v0.30.0, MIT, handle MPEG-TS.
- [x/sys](licenses/sys.txt) v0.39.0, BSD, opens private Windows rewind files.
- [x/net](licenses/net.txt) v0.48.0, BSD, supplies multicast and DNS primitives.
- [protobuf](licenses/protobuf.txt) v1.36.12, BSD, encodes Cast control frames.
- [pyatv](https://github.com/postlund/pyatv) 0.18.0, MIT, is an optional
  runtime dependency installed separately for AirPlay. Check the low-level
  streaming API, pairing and volume behavior before changing the version.
