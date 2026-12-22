# Desktop release candidates

These are private local and CI test packages. See the [distribution review and manual update policy](distribution.md). Keep the previous installation and a private backup until the new one has passed its daily-use checks. Version 0.1.0 comes from the CMake project. CI identifies the source revision and Qt kit for each build.

## Linux x86-64

Start from the [Release build with deployed Qt](../../README.md#check-an-installed-build).
The AppImage packs the installed application, audio helper, Qt libraries, QML modules, Wayland and XCB plugins, artwork, licenses and desktop entry. It uses the host's display, graphics, audio and network services. A Linux host with compatible system libraries is still required. The optional Omarchy companion is separate.

Run these commands at the repository root. The first command downloads the two missing AppImage build tools only when requested. The packager checks their SHA-256 hashes on every run, including cache hits. The tool versions match Yakker's Type 2 packaging setup. An unexpected digest stops the build. For offline packaging supply `--tools DIRECTORY` with the pinned `appimagetool` and `runtime` files instead of `--fetch-tools`.

```sh
bin/package-appimage build/package build/verified-package --fetch-tools --check-desktop
cd build/verified-package
sha256sum -c *.AppImage.sha256
chmod +x *.AppImage
./a-sports-app-0.1.0-linux-x86_64.AppImage --version
```

The launcher opens live mode by default. To inspect the offline demo on a host without FUSE, run the following from that directory. Leave off `--mode demo` only when ready to use the active profile.

```sh
./a-sports-app-0.1.0-linux-x86_64.AppImage --appimage-extract-and-run --mode demo
```

For repeated launches without FUSE, extract once in an empty directory with `--appimage-extract` and run `squashfs-root/AppRun`. Keep the whole extracted directory together. The AppRun wrapper keeps the runtime alive through profile changes. The desktop entry and icon are inside the image. Building a candidate changes no host launchers.

AirPlay discovery is built in. Pairing and streaming use the [optional private sender](../../audio/README.md#airplay). Keep that environment outside the package and set `SPORTS_AIRPLAY_PYTHON` to its absolute interpreter path when launching. This avoids reinstalling the sender on each update. The package never installs Python dependencies at startup.

## Windows and macOS

The [desktop workflow](../../.github/workflows/desktop.yml) builds two Windows x64 Qt configurations, one Intel Mac configuration and two Apple Silicon configurations. For a native build use `python bin/package-native build/package build/verified-package` with the native toolchain from the workflow. Use a fresh output directory. On a Mac use `python3`.

- Windows ZIPs contain a versioned folder. Extract it intact and launch `bin/a-sports-app.exe --mode live`. The checker examines both x64 binaries and the app's version resource.
- Mac ZIPs contain `a-sports-app.app`. The packager signs the helper and bundle ad hoc, preserves framework links with ditto and checks both signatures, CPU architecture, icon, bundle identity and speaker permission declarations after extraction. These are test signatures. Developer ID signing and notarization remain open.
- All native ZIPs undergo the installed-app checks from an extracted path containing spaces and accented characters. In private repositories the workflow retains each passing candidate, checksum and file inventory as a build artifact. The Linux compatibility job also tests the older Qt kit. No job publishes a public release.

## Upgrade and rollback

1. Keep both versions in separate directories. Save a copy of the current profile, DVR metadata and audio while idle. A metadata snapshot alone does not contain media. The app's [import rollback](../../README.md#import-from-sportray-and-yakker) switches between profile copies.
2. Finish active work before replacing a package. For a routine upgrade, launch the replacement against the same profile without reimporting. Verify favorites, alerts, remembered speakers, delays, upcoming schedules, saved playback and bookmarks.
3. On Linux, the login recorder uses a private copy of the helper. Opening a newer app leaves that copy running. To refresh it, wait for an idle interval away from the next recording. In **Library → Recording settings**, choose **Switch to local recording**, then **Start recorder at login**. Confirm the next start and readiness. Retry reconnects an existing owner and does not replace it.
4. Before using an older build that predates speaker preferences, use the current app to return to a compatible profile or restore the pre-upgrade copy. The 9E app rejects unknown preference keys. Keep newer recordings and clips separate from any restored snapshot. Check restored schedules before re-enabling them. The restore operation pauses them intentionally.

For an isolated rehearsal add `--previous DIRECTORY` to either packaging tool or `bin/check-package`. Use a trusted earlier install for the same OS and CPU. Supply the directory containing `bin`, the directory containing the Mac app, or the extracted AppImage's `squashfs-root/usr`. The newer package checks the earlier import, active weekday schedule and progress. The original client verifies rollback. On Linux the older helper starts one capture under a test service manager, the candidate joins it, and a separate idle handoff refreshes the installed helper. The harness has no host service manager or notification access.

## Linux evidence · December 21, 2026

The original Qt 6.12.1 Release build passed 19 test groups. The [distribution review](distribution.md#package-evidence) added package inventory tests and all 20 groups passed on the updated candidate. The AppImage was tested through extraction on this Linux desktop. No FUSE device was present. The previous installation was the checksum-verified Phase 9E archive. The app files and runtime libraries were staged independently of the trial installation.

| Measurement | Result |
| --- | --- |
| AppImage size | 107.6 MiB |
| Radio first frame, extracted install | 172 ms median |
| Radio first frame, extract on each launch | 362 ms median |
| Scene switching over 20 passes through 28 scenes | 560 switches, 43 ms median of per-pass p95 readiness |
| Test process resident memory, first and last five passes | 164.8 MiB and 164.8 MiB median |

The [benchmark](../../bin/benchmark-artwork) measured seven launches after warm-up per mode with offscreen software rendering. The scene driver used the installed Qt libraries with motion disabled. Memory is for that driver, excluding the radio helper. Repeat with `--appimage PATH` and the matching `--tests PATH --cycles 20`. No mounted startup or GPU timing is implied.

The native CI workflow passed actionlint. Linux fixture checks covered archive handling, Windows resource compilation and native icon formats. The recorder test executable cross-compiled for all three non-Linux architectures. Native packaging, graphical behavior and hardware playback still require the corresponding runners and machines.
