# Local audio helper

This Phase 1 player decodes an original 64-second instrumental loop,
[`ballpark.mp3`](ballpark.mp3), embedded at build time. It has no network
input, user file access, station catalog or recording support. The sample
was synthesized from chords, bass, melody and percussion for this preview.
No external decoder, music file or streaming account is required at runtime.

Build from this directory with Go 1.23 or newer and cgo enabled. Use a native
C compiler, including MinGW-w64 GCC on Windows. The main CMake build places
the helper beside the Qt executable.

```sh
go build -mod=readonly -o a-sports-audio .
go test -mod=readonly ./...
```

The device opens on Play and closes on Pause, Stop, Quit and input EOF.
Linux uses PulseAudio or ALSA, Windows uses WASAPI, DirectSound or WinMM, and
macOS uses Core Audio. Failure returns an error. The explicit
`--null-output` option sends the same decoded audio to miniaudio's silent
backend for tests. It verifies callback timing and state without proving
audible output. Playback loops automatically.

## Pipe protocol v1

The parent writes one UTF-8 JSON object per line to standard input. Replies
and progress events use standard output. Diagnostics use standard error.
Limit each message to 65,536 bytes including the newline. Oversized input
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
No desktop clock synthesizes the playback state. Device loss stops playback
and emits an error. An owner can restart the helper and perform a new
handshake.

## Dependencies

- [go-mp3](licenses/go-mp3.txt) v0.3.4, copyright 2017 Hajime Hoshi,
  Apache License 2.0, decodes the embedded MP3 into stereo signed PCM.
- [malgo](licenses/malgo.txt) v0.11.24, public domain, provides native device
  access. Its bundled miniaudio uses the public domain license option.
  This pin matches Yakker's Go player. Recheck the null backend enum against
  the bundled miniaudio header before changing it.
