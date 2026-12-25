"""Check the Git index and representative source and local-data paths offline."""

from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
LOCAL = {
    ".env", ".env.production", ".codex/notes.md", ".aws/credentials", "config.local.json",
    "profile.json", "data/imports/example/profile.json", "audio/recordings.json",
    "recordings/show.opus", "audio/testdata/show.mp3", "clips/clip.wav", "private/station.json",
    "speaker-pairings.json", "backups/metadata.json", "credentials.pem", "signing/key.p12",
    "share/certificate.pfx", "scores/tests/fixtures/nhl/profile.json", "audio/internal/relay/secrets.go",
    "debug.log", "diagnostics.txt", "crash.dmp", "station-cache.sqlite", "Desktop.png",
    "ROADMAP.md", "docs/notes.md", "docs/screenshots/preview.jpg", "planning/release.md",
    "media/live-profile.png", "media/private/following.png", "media/recording.opus",
    "build/release/app.AppImage", "build-debug/compile_commands.json", "tests/__pycache__/test.pyc",
    "src/session.local.cpp", "tests/private/results.py", "audio/ballpark-copy.mp3",
}
SOURCES = {
    "src/macmedia.mm", "src/windowsmedia.cpp", "src/mediakeys.h", "src/nowplaying.h",
    "README.md", "USER_GUIDE.md", "DEVELOPMENT.md",
    "media/welcome.png", "media/library.png", "media/vancouver.png", "media/station-info.png",
    "media/following.png", "media/game-day.png", "media/record-by-team.png",
    "media/score-protection.png", "media/radio.png", "media/compact.png", "media/mini.png",
    ".github/workflows/desktop.yml", "LICENSE", "CMakeLists.txt", "src/main.cpp", "ui/Main.qml",
    "audio/ballpark.mp3", "audio/testdata/tone.aac", "audio/testdata/tone.ts", "audio/stations.json",
    "assets/scenes/boston.png", "assets/teams/bos.svg", "tools/media-review/team-sources.tsv",
    "scores/tests/fixtures/espn/epl-live.json", "tests/source_policy.py", "bin/package-native",
}


def paths(args, data=None):
    result = subprocess.run(["git", "-c", "core.excludesFile=/dev/null", *args], cwd=ROOT,
                            input=data, stdout=subprocess.PIPE, check=True)
    return set(result.stdout.decode("utf-8").split("\0")) - {""}


def main():
    tracked = paths(["ls-files", "-z", "--cached"])
    probe = "\0".join(sorted(tracked | LOCAL | SOURCES)) + "\0"
    ignored = paths(["check-ignore", "-z", "--no-index", "--stdin"], probe.encode("utf-8"))
    if ignored & tracked:
        raise SystemExit(f"{len(ignored & tracked)} ignored paths are still tracked. Review git ls-files -ci --exclude-standard.")
    if LOCAL - ignored or SOURCES & ignored or SOURCES - tracked:
        raise SystemExit(f"Unexpected Git policy for {sorted((LOCAL - ignored) | (SOURCES & ignored) | (SOURCES - tracked))}")
    print(f"Checked {len(tracked)} tracked paths, {len(LOCAL)} local exclusions and {len(SOURCES)} required inputs.")


if __name__ == "__main__":
    main()
