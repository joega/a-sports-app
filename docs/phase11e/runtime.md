# Linux runtime review

Reviewed December 21, 2026 against the 0.1.0 x86-64 candidate, SHA-256 `50d03ecff0874e8db0f50933bb6a0cd0cdccaed62a5a4ccea869eb483178b37f`. This identifies the input to the review. Rebuilding with notices changes the digest. **Public distribution remains blocked** pending the source, license and replacement checks below.

## What the image contains

The extracted `usr/lib`, `usr/plugins` and `usr/qml` trees contain 142 regular files, excluding symlinks. All matched the 6.12.1 Linux gcc_64 SDK byte for byte. The 36 Qt libraries, 57 general plugins and 23 QML plugins also matched their Qt SPDX file checksums. All 116 records offer LGPL-3.0-only. The other 26 files are 23 QML module descriptors and ICU 73.2 data, internationalization and common libraries. Use the matching ICU release notice, including its data credits.

| SDK binary SPDX document | Shared objects |
| --- | ---: |
| qtbase | 47 |
| qtdeclarative | 58 |
| qtimageformats | 5 |
| qtsvg | 3 |
| qtwayland | 3 |

Generate a fresh report from the actual image and the SDK used to build it. Set `IMAGE` and `QT_KIT` to absolute paths, with the latter ending in `6.12.1/gcc_64`. Run from the repository root.

```sh
work=$(mktemp -d)
(cd "$work" && "$IMAGE" --appimage-extract)
python3 tools/runtime-review/qt.py "$work/squashfs-root/usr" "$QT_KIT" > "$work/Qt-attributions.txt"
"$IMAGE" --appimage-version
"$IMAGE" --appimage-help
```

The [inventory tool](../../tools/runtime-review/qt.py) follows SDK package ownership and bundled dependency edges from deployed binaries. The original run returned 65 attribution records, including duplicate uses and potentially conditional code. It does not establish source completeness, authenticate the SDK, check missing plugins or analyze the app executables. Keep the report and original SDK records with each build.

* Resolve each record against the matching Qt source tree and its attribution files. Carry applicable copyright, license, acknowledgment and NOTICE texts into the package. In particular check HarfBuzz 15.1.0, libpng 1.6.59, libjpeg-turbo 3.2.1 and its IJG acknowledgment, PCRE2 10.49 and its exception, libtiff 4.7.2, libwebp 1.6.0, QML's assembler, Yoga, protocol definitions and Unicode data. Check Apache notices, Qt's custom license references and source availability for MPL-covered public suffix data. An SDK license expression alone cannot supply these materials.
* Follow the [Qt open-source guidance](https://www.qt.io/development/open-source-lgpl-obligations) and [LGPLv3 section 4](https://www.gnu.org/licenses/lgpl-3.0.html#section4). Preserve the prominent Qt notice and both GNU texts. Provide corresponding source for the distributed libraries, modifications and build scripts alongside the download. Document extraction, replacement with compatible user-built libraries and plugins, and relaunch through the extracted `AppRun`. Verify replacement works and that signing and distribution terms permit modification and reverse engineering for debugging those changes.
* ELF dynamic dependencies include host glibc, libstdc++, GTK, GL/EGL, XCB, Wayland, D-Bus, font, compression and other libraries. Some apply only to optional plugins. Reconcile the files actually copied with host dependencies on each target. For example the GTK plugin requests system HarfBuzz while Qt also has a bundled HarfBuzz record. The Qt OpenSSL backend plugin does not include separate OpenSSL shared objects in this image.

## Texts included in the reviewed build

The [Qt notice](../../share/Qt.txt.in) records the configured application and Qt versions. The [GNU license texts](../../share/licenses/) are verbatim copies from the Linux qt6-base license directory. The [ICU notice](../../share/licenses/icu-73.2.txt) is the unmodified [Unicode release-73-2 file](https://github.com/unicode-org/icu/blob/release-73-2/icu4c/LICENSE), SHA-256 `f3005e195ff74d8812cc1f182a1c446fab678d70a10e3dada497585befee5416`. The Linux 6.12.1 AppImage build runs the SDK comparison on the staged files, saves the attribution report inside the image and checks it after extraction. Regenerating it from the final image gave identical output. Recheck ICU versions and source texts when changing kits. Other Qt versions and native kits need separate reports.

## AppImage launcher

The Type 2 runtime in the image reports [fedfad5](https://github.com/AppImage/type2-runtime/commit/fedfad5). The pinned input runtime has SHA-256 `617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46`. The packaging utility itself stays on the build host. The launcher's own help and [upstream notice](https://github.com/AppImage/type2-runtime/blob/fedfad5/LICENSE) identify five statically linked dependencies.

The [review directory](../../tools/runtime-review/) includes the unmodified runtime license and upstream texts for [libfuse 3.15.0](https://github.com/libfuse/libfuse/blob/fuse-3.15.0/LGPL2.txt), [squashfuse 0.5.2](https://github.com/vasi/squashfuse/blob/0.5.2/LICENSE), [zstd 1.5.6](https://github.com/facebook/zstd/blob/v1.5.6/LICENSE) and [zlib 1.3.2](https://github.com/madler/zlib/blob/v1.3.2/LICENSE). The [build script](https://github.com/AppImage/type2-runtime/blob/fedfad5/scripts/common/install-dependencies.sh) pins the first two. The latter two versions are inferred from runtime strings. Confirm the exact build inputs, obtain the matching [musl copyright file](https://git.musl-libc.org/cgit/musl/tree/COPYRIGHT) and preserve all component credits. Resolve the static libfuse LGPL 2.1 source and relinking requirements, including the runtime build materials, before release. Rebuilding the launcher from archived inputs would make that check reproducible.

## Other packages

A Linux archive without the Type 2 launcher omits its static dependencies. A system Qt installation can have a different dependency set. For Windows check each actual ZIP for MSVC redistributables, MinGW/UCRT dependencies of the Go helper, graphics DLLs, TLS backends and Qt plugins. For Intel and Apple silicon Mac packages inspect each embedded framework, plugin, helper and dylib, including install names and signing constraints on replacement. Match notices and source to the specific SDK and architecture. No native ZIP was reviewed here.
