# Audio distribution review

**Public release remains on hold.** The [installed inventory](../../audio/licenses/audio.txt) maps ten production Go modules to license texts and includes Shine relinking instructions. Both demo and live modes use the same helper. Disabling a speaker in preferences leaves its encoder in the binary.

## Reproduce the review

After building the audio target, run the following from the checkout root with the same Go toolchain. Substitute the actual CMake build directory for `build`.

```sh
python3 audio/check_notices.py build
```

The check runs `go list -deps -mod=readonly` with cgo enabled and workspaces disabled for Linux x64, Windows x64 and both Mac architectures. All four resolved the same inventory locally. It compares each module's LICENSE with the distributed copy, ignoring only Shine's form feeds and platform line endings. Go's own LICENSE matches sys.txt. The separate miniaudio notice comes from malgo's bundled header. Windows also embeds the Go time zone archive and a Go-derived zone map.

The [native build](../../cmake/Opus.cmake) verifies archive hashes. The check compares both COPYING files and groups supplementary C and header notices across codec variants, including the resampler, Windows Unicode support and the preserved Berlin attribution. Reinspect new or changed source and license formats manually when updating pins. This check inventories sources. For each actual extracted package, compare the helper's `go version -m` output against the inventory, record the toolchain and build flags, inspect native dependencies and verify the installed notice directory. Recheck any nonstandard build such as BoringCrypto or a system codec substitution.

## Private Shine relink rehearsal

On Linux, start with a CMake build containing the pinned static archives and a populated Go module cache. Use a new scratch directory for each run. From the checkout root run

```sh
python3 audio/rehearse_shine.py build build/11e4/shine
```

The [rehearsal](../../audio/rehearse_shine.py) copies the helper and cached Shine module into scratch, disables module downloads and changes only the staged module reference and encoder constructor. It builds the complete helper with the CMake Go flags and verifies both the replacement in Go build metadata and the diagnostic marker in the resulting executable. Keep these marked builds private.

On Linux x64 with Go 1.27.4, the binary reported Shine v0.2.0 replaced by `../shine-mp3`. Its silent demo acknowledged hello, play and quit and reported 64,044 ms of audio. Both `TestSonosStream` and `TestSonosStreamWriteError` printed the marker from the modified encoder and passed. The tests exercise generated stereo tones, decoded MP3 output, mute and a closed pipe without a speaker or radio stream.

This demonstrates local relinking with cached dependencies and existing native archives. The [offline source kit](audio-source.md) repeats this exercise on Linux starting from empty caches. Repeat it on each target before release. The scratch tree does not contain all third-party dependencies and build inputs.

## Release decisions

- **Shine MP3** is linked directly. For downloads, plan to provide the exact unmodified or patched Shine source and the complete rebuild materials alongside each binary under [section 6](../../audio/licenses/shine-mp3.txt). Include the matching app revision, dependencies, embedded inputs, native source archives, build scripts and instructions. Test a modified library rebuild from those materials in a clean directory. Record the public source location and hashes and review any signing or license restrictions on modification and debugging. The private kit still needs a distribution review and a release-specific rebuild on each target.
- **AAC** upstream flags possible patent licensing for AAC, HE-AAC and HE-AAC v2 in the [pinned README](https://github.com/gen2brain/aac/tree/v0.2.1#license). Obtain a distribution decision for the intended markets and uses. The MIT text covers the decoder code. Review the [Opus patent references](../../audio/licenses/opus.txt) as part of that decision.
- **Media and integrations** need separate clearance. The [helper README](../../audio/README.md) describes the synthesized demo. Preserve its provenance. Yakker's MIT notice accompanies the adapted code and station data. Confirm broadcaster terms for playback, recording and relay. The embedded AirPlay scripts use a separately installed pyatv environment. Reaudit its full dependency set before ever bundling it.
