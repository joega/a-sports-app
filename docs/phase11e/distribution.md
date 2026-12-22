# Distribution review · 0.1.0

**Keep these candidates private.** The app works as a personal installation. Public redistribution remains on hold. A passing build demonstrates that a package works in the test environment. It cannot establish rights to the content, identify a publisher or qualify hardware.

## Release decision

| Area | Evidence on hand | Before sharing with others |
| --- | --- | --- |
| Media and services | Hashed resource list and source records | Resolve use of the 993 marks, generated scenes, sample, station streams, schedules and scores, or remove unresolved material from all outputs. Review source-only fixtures and screenshots too. |
| [Qt and launcher](runtime.md) | Linux SDK comparison, Qt notice, GNU texts, ICU credits, 65 third-party records and five runtime notice files | Complete component-specific license texts, identify the musl input, verify matching source and relinking for Qt and the launcher, then inspect each native kit. |
| [Helper](audio.md) | Embedded dependency versions, upstream terms and [offline rebuild](audio-source.md) | Review AAC and other codec use for the target markets. Check source-kit contents and test the exact final kit on all intended hosts. |
| Packaging | Linux AppImage and test archive passed on this host | Complete 11E.5 on representative hardware, including a mounted Linux launch. Collect native package evidence and run installer, upgrade and rollback checks on each OS. |
| Publisher | Manual updates and release order documented | Choose the publisher, protected signing identities and trusted download location. Verify final signatures, notarization on Mac, hashes and source availability. |

Retain the evidence with each exact build and revisit it after dependency, artwork, provider, packaging or signing changes. These are engineering findings. Rights questions need a decision for the actual audience and distribution method.

## Package evidence

All three packaging scripts inspect the extracted copy before producing an archive, a SHA-256 file and an adjacent `.inventory.json` in the output directory. The inventory binds the archive name and digest to the app and Qt versions, actual Go toolchain and linked module versions, and relative file hashes or symlink targets. Its root is the AppImage filesystem, the top-level app folder in the Windows or Linux archive, or the directory containing the Mac bundle. It excludes archive metadata such as file modes. Keep the archive digest too. The inventory is unsigned and is not a complete software bill of materials.

The checker compares packaged notices with the checkout, rejects changed notices and unreviewed Go module versions or local replacements, and rejects links outside the extracted tree. Notices live under `share/licenses/a-sports-app` in an install prefix or `Contents/Resources/licenses` on Mac. The AppImage prefix is `squashfs-root/usr` after extraction. A Qt-only install keeps Yakker's notice because it still embeds the station catalog.

The December 21 Linux AppImage has SHA-256 `0307d2d51102ebca893e992d444324944367048548168d69a81c7dc9d8658811`. A fresh extraction matched all 220 inventory entries. The 14 additions to the earlier candidate were notice files. All existing files matched byte for byte. The test tarball had 210 entries. Windows and Mac archive layouts were exercised with local fixtures only.

## Content and services

The [media inventory](media.md) covers the app resources, sample, station directory, provider data, sports listings and source-only material. Retain the private artwork for this trial. Before sharing a build, document the basis for each use or omit the affected inputs and test the fallbacks. The Linux release job saves the hashed build inputs with its private candidate. No artwork is fetched or removed by this check.

## Audio helper

The [audio review](audio.md) maps the ten Go modules and native codec sources to the shipped notices. Keep the tested Shine relinking instructions and obtain a decision on codec usage for each distribution market. The private Linux exercise makes no claim about Windows or macOS binaries.

## One update path

For the trial, keep the existing installation. Use a complete, manually selected package for every update. No background update checks, silent downloads, startup dependency installs or separate helper releases. Keep the optional AirPlay sender environment and Omarchy companion separate. Automatic updates would require a separate design and review.

1. Pick the correct OS and CPU from a known build. Record the source commit, Qt kit, filename and artifact SHA-256. Different test builds can share version 0.1.0. Never infer freshness from that number alone.
2. For any future public release, use one owner-controlled HTTPS release page with an immutable version per release, signed checksums, release notes, known limitations, source materials and rollback instructions. Publish a new version for corrections. Mark a bad release withdrawn and identify the last safe version. Keep prior backups available. Never reuse an existing version for changed public bytes.
3. Verify provenance **before executing or extracting**. Check the checksum list's detached signature against a previously trusted publisher fingerprint, then the downloaded file against its entry. Check platform signatures as applicable. Reject unexpected publishers, hashes, architectures or downgrades. A checksum downloaded beside an unsigned package only detects corruption.
4. Wait for an idle window, save the profile, library metadata and media, and stage the complete package beside the old one. Follow the [upgrade and rollback rehearsal](README.md#upgrade-and-rollback) including the Linux login helper. Confirm one recorder and one alert owner. Keep the previous package and compatible profile until the next scheduled recording and playback succeed.

## Signing and release order

There is no publisher identity configured here. Test builds use no signing credentials. The following steps describe a future release, and require separate owner authorization. Keep signing keys outside the checkout and ordinary CI. A protected release job or trusted workstation must take the reviewed commit and its approved dependencies. Avoid exposing secrets to pull requests.

| Platform | Test output today | Evidence required before public release |
| --- | --- | --- |
| Linux x86-64 | Unsigned AppImage | Verify the final runtime and payload, mounted and extracted, then cover the final file with the signed release checksum list. No embedded signature is assumed. |
| Windows x64 | Unsigned ZIP | Authenticode-sign the app and recorder with the intended publisher's code-signing identity and SHA-256 digest. Use a trusted RFC 3161 timestamp with SHA-256. Preserve vendor signatures. Repack, extract, run `signtool verify /pa /all /v` on both executables and check the signer and timestamp. Test a clean machine. |
| macOS Intel and Apple Silicon | Two ZIPs, ad hoc signatures | Sign nested helpers, frameworks and plugins inside out, then the app with Developer ID Application, secure timestamps and hardened runtime. Review entitlements and verify Qt rendering, external audio and library replacement. Submit a ZIP with `xcrun notarytool submit … --wait`, require acceptance and inspect the log. Staple and validate the **app**, re-create the ZIP with ditto, then extract and check with `codesign --verify --deep --strict`, `xcrun stapler validate` and `spctl --assess --type execute` on a clean Mac. |

Signing changes bytes. Repeat the package, upgrade and hardware checks on the final signed artifacts. Generate the final inventory and checksums after signing, stapling and archiving. Sign the checksum list last, including the inventory and source archives. Verify again from the release download before announcing it. For key rotation, authenticate the replacement fingerprint independently before using it.

The [desktop workflow](../../.github/workflows/desktop.yml) has read-only repository permissions. It builds and tests on all configured runners. Only a private repository retains packaged artifacts. [GitHub permits readers to download workflow artifacts](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts). Review access before enabling a remote. The repository itself includes artwork, test fixtures and screenshots, so making the source tree public also needs review.

Platform references include [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), [Mac packaging](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution), [Microsoft SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool), [signature verification](https://learn.microsoft.com/en-us/windows/win32/seccrypto/using-signtool-to-verify-a-file-signature) and [AppImage signatures](https://docs.appimage.org/packaging-guide/optional/signatures.html).
