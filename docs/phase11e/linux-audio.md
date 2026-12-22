# Linux native audio qualification

On December 21, 2026, three consecutive Linux x86-64 runs passed with the helper extracted from the private AppImage. Its SHA-256 was `ebbf184fcbbfbe49f0b675bd2f5f1d5cd84bb0dff2d62c6bfe94b7aa724cf5e6`. The host provided PipeWire 1.6.12, WirePlumber 0.5.19 and libpulse 17.0.0.

## Repeat from the checkout root

Use Python 3 and a Linux environment with `dbus-daemon`, `pipewire`, `pipewire-pulse`, `wireplumber` with the policy profile, `pactl` and `parec` available in `/usr/bin` or `/bin`. The environment must allow binding local Unix sockets. Use a short scratch path to stay within the Unix socket path limit.

```sh
mkdir -p build/11e5/audio
helper=build/11e4/recheck/squashfs-root/usr/bin/a-sports-audio
sha256sum "$helper"
TMPDIR="$PWD/build/11e5/audio" python3 -B tests/native_audio_linux.py "$helper"
```

The [test](../../tests/native_audio_linux.py) starts its own session bus and audio services with a fresh home and runtime directory, an empty ALSA configuration and no connection to the system bus. RTKit and system bus warnings are expected. WirePlumber runs only its policy profile. The test verifies the private Pulse socket, zero cards, two null sinks and matching helper outputs before playback. It selects an explicit device and uses the embedded demo at half volume. No live stream or desktop profile is needed.

## Observations

Each fresh monitor captured 500 ms of mono 48 kHz signed 16-bit PCM. To pass, more than 480 of 24,000 samples must exceed 32 in absolute value. Peak values below are observations, not exact pass criteria.

| Action | Monitor | Absolute peak out of 32,768 |
| --- | --- | ---: |
| Start playback | first | 7,683 |
| Switch while playing | second | 3,300 |
| Resume after pause | second | 2,194 |
| Remove first and attempt to select its stale ID | second | 4,750 |

The sole playback stream followed the selected device. Switching left the private default unchanged. Pause removed the stream and held the cursor. The stale selection returned an error, playback recovered on the second sink and a rescan showed only that sink. Stop reset the cursor and left no playback or monitor streams. The helper exited successfully. The test reaps its child processes and removes the temporary directory. A separate run with `/usr/bin/false` in place of the helper failed as expected and left no temporary runtime directory.

This qualifies the extracted helper through the native PulseAudio client and PipeWire virtual devices. Physical speakers, unplugging the active device, ALSA fallback, listening quality, live radio, desktop UI and other operating systems remain outside this check.
