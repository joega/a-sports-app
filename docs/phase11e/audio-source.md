# Private offline helper source kit

This Linux rehearsal covers the Go audio helper, its embedded inputs and native codecs. Keep the ZIP private. It has no upload or publication step.

## Reproduce

Use a checkout at the candidate commit with the ten Go modules cached, Python 3.10+, Go 1.24+ with cgo, a native C compiler, GNU Make and CMake 3.21+. Use the original CMake build with its downloaded codec archives still in place or both codec cache variables pointing to local archives. Use a fresh output path.

```sh
out=build/11e4/source-test/local
mkdir -p "$out"
python3 tools/audio-source/pack.py build/11e-candidate "$out/kit.zip"
python3 tools/audio-source/pack.py build/11e-candidate "$out/repeat.zip"
cmp "$out/kit.zip" "$out/repeat.zip"
python3 -m zipfile -e "$out/kit.zip" "$out/extracted"
python3 "$out/extracted/audio-source/rebuild.py" "$out/work"
```

The [packer](../../tools/audio-source/pack.py) reads the audio tree, root license and codec CMake files from Git HEAD. It includes the [rebuild instructions](../../tools/audio-source/README.md), standalone CMake entry point and rebuild script from the tool directory. Preserve these files with the candidate. The packer checks both archive hashes against the committed CMake recipe and writes sorted ZIP entries with fixed timestamps. Reproducibility here assumes identical upstream files, including cached Go proxy metadata.

Treat the ZIP as unverified until the extracted rebuild passes. The [rebuild](../../tools/audio-source/rebuild.py) starts with empty module and build caches, uses only the extracted file proxy, checks the committed Go sums and disables the proxy before compiling. CMake verifies the two archives again and builds the static libraries. The [notice and Shine checks](audio.md) then run against these inputs. The kit also includes commands for editing and rebuilding the private encoder copy.

## Local evidence and limits

The Linux x64 rehearsal used Go 1.27.4 and GCC 16.2.1. Two assemblies of audio revision `552bc04fdea04bfbec8fa9f1c68cc74491b1eabe` were byte-identical with SHA-256 `804f163aa43cf8ef8bf2c872eafc48adbb4eb897bc798f2671e5990a27a42b65`. The kit held ten module ZIPs plus proxy metadata, including transitive module manifests. Adding a file to the Shine ZIP in a separate extraction caused a Go checksum failure before compilation.

From an extracted copy, Go verified the modules and CMake compiled Opus 1.5.2 and libopusenc 0.2.1. The four platform source checks passed. The relinked Linux helper reported the local Shine replacement, acknowledged silent playback of the 64,044 ms demo and emitted the diagnostic in both passing Sonos encoder tests.

The private kit includes whole upstream archives. Review non-build inputs before distribution, including Shine's test WAV, go-mp3 example recordings, AAC samples and the x/sys Windows executable fixture. These are inside the module archives and are not executed by this rehearsal. Retain a reviewed kit for each actual release and verify the user-facing source location, terms and hashes alongside the binary. Windows and macOS still need host-specific rebuild testing. The kit excludes Qt, the main desktop app and its distribution requirements.
