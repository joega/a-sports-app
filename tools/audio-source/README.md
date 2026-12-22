# Private Linux audio rebuild

Use Python 3.10+, CMake 3.21+, GNU Make, a native C compiler and Go 1.24+
with cgo support. From this extracted directory run the following with a
new build path on a writable volume.

```sh
python3 rebuild.py ../private-build
```

This verifies the Go modules against audio/go.sum, compiles both pinned
native libraries, checks notices, rebuilds with a diagnostic in the
Shine constructor and runs local playback and encoder tests. The original
Go module ZIPs and metadata are under proxy. The modified sources are
in the build directory under relinked/shine-mp3 and relinked/audio.

To try your own Shine edits, change the private copy under relinked/shine-mp3.
Use the following from the extracted directory with the same build path.

```sh
work="$(cd ../private-build && pwd)"
cd "$work/relinked/audio"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local CGO_ENABLED=1
export GOMODCACHE="$work/modules" GOCACHE="$work/cache" TMPDIR="$work"
export CGO_CFLAGS="-O2 -g \"-I$work/native/opus/include/opus\""
export CGO_LDFLAGS="\"-L$work/native/opus/lib\""
go build -mod=readonly -trimpath -buildvcs=false -o ../a-sports-audio .
go test -mod=readonly -trimpath -count=1 -run '^TestSonosStream' .
```

The diagnostic copy is for private verification. Keep it separate from
any installed app, service or personal profile. See audio/licenses/audio.txt
and the adjacent license files for dependency terms.
