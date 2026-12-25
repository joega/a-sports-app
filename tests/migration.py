#!/usr/bin/env python3
"""Migrate isolated legacy profiles and a real two-part loopback recording."""

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from recorder_recovery import exercise, helper, recording_ready, stream


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")
    path.chmod(0o600)


def read(path):
    return json.loads(path.read_bytes())


def snapshot(path):
    return {p: p.read_bytes() for p in path.rglob("*") if p.is_file()}


def saved_audio(library):
    index = read(library / "recordings.json")
    files = [Path(r["folder"]) / r["filename"] for r in index["recordings"]]
    files.extend(Path(c["path"]) for c in index["clips"])
    return {p.name: p.read_bytes() for p in files}


def profiles(root):
    legacy = root / "legacy"
    write(root / "config/live/profile.json", dict(version=1, settings=dict(
        favoriteTeams=["nfl:2"], favoriteStations=["wscr"], highContrast=True)))
    write(root / "config/live/stations.json", [dict(
        id="custom-local", name="Local", city="", url="https://private.invalid/current")])
    now = dt.datetime.now(dt.timezone.utc)

    def watch(key, days):
        return dict(gameId="nhl:" + key, league="nhl", providerGameId=key,
                    startTime=now.isoformat(), createdAt=(now - dt.timedelta(days=2)).isoformat(),
                    expiresAt=(now + dt.timedelta(days=days)).isoformat())

    flags = dict(gameStart=True, scoreChange=False, gameFinal=True, closeGame=False, pregameReminder=True)
    write(legacy / "sportray-desktop/profile.json", dict(
        schemaVersion=1, favoriteTeamIds=["nba:19", "mlb:3"], alertsEnabled=True,
        tickerEnabled=True, liveMode=True, watchedGames=[watch("123", 1), watch("456", -1)],
        gameStart=False, closeGame=True, pregameReminder=True, pregameReminderLeadMinutes=60,
        tickerPosition="top", tickerSpeed="fast", teamNotifications={"mlb:3": flags},
        dedupe={"fingerprint": "old-alert"}))
    write(legacy / "sportray-widget/sportray.json", dict(
        schemaVersion=3, favoriteTeamIds=["mlb:3", "nhl:4"], notifications={"enabled": True},
        ticker={"enabled": False, "position": "bottom", "speed": "slow"},
        teamNotifications={"mlb:3": dict(flags, gameStart=False), "nhl:4": flags},
        transitionDedupe={"fingerprint": "old-alert"}))
    station = "user-" + "a" * 32
    write(legacy / "yakker-desktop/desktop.json", dict(
        Listening=dict(Volume=33, Muted=True, Station="wbz-fm"), Buffer=5, Minutes=93,
        Favorites={"wbz-fm": True, "weei-fm": True},
        Custom=[dict(ID=station, Name="Desktop", StreamURL="https://private.invalid/desktop")]))
    write(legacy / "yakker-widget/shell.json", dict(bar={"right": [
        dict(id="unrelated", accessToken="unrelated-access-token"),
        dict(id="io.github.joega.yakker", stationId=station, volume=81, bufferMinutes=15,
             favorites=[station, "weei-fm"])]}))
    write(legacy / "yakker-widget/stations.json", [dict(
        id=station, name="Widget", city="Boston", streamUrl="https://private.invalid/widget")])
    return "custom-" + station


def recordings(folder, executable, mp3):
    # Exercise verifies original playback before the split-index conversion.
    with stream(mp3.read_bytes()) as fixture:
        exercise(executable, folder, *fixture)
    index = read(folder / "recordings.json")
    index["version"] = 1
    second, = [r for r in index["recordings"] if r.get("parentId")]
    second["resumePosition"] = 0.25
    write(folder / "recordings.json", index)
    clip = folder / "highlight.opus"
    clip.write_bytes((Path(second["folder"]) / second["filename"]).read_bytes())
    clip.chmod(0o600)
    os.utime(clip, (1700000000, 1700000000))
    stamp = dt.datetime.fromtimestamp(clip.stat().st_mtime, dt.timezone.utc).isoformat()
    write(folder / "library.json", dict(
        version=1, bookmarks={second["id"]: [dict(id="mark", name="Opening", position=0.1)]},
        clips=[dict(id="highlight", title="Highlight", path=str(clip), createdAt=stamp,
                    modifiedAt=stamp, bytes=clip.stat().st_size, stationName="Loopback",
                    durationSeconds=second["durationSeconds"], sourceRecordingId=second["id"],
                    sourceStart=0)]))
    return index


def verify_files(target, station, original, originals):
    settings = read(target / "profile/profile.json")["settings"]
    assert settings["highContrast"] and settings["ticker"]
    assert settings["alerts"] is False and "old-alert" not in json.dumps(settings)
    assert settings["tickerPosition"] == "top" and settings["tickerSpeed"] == "fast"
    assert settings["reminders"] and settings["reminderMinutes"] == 60
    assert settings["closeAlerts"] and not settings["startAlerts"]
    flags = dict(startAlerts=True, scoreAlerts=False, finalAlerts=True, closeAlerts=False, reminders=True)
    assert settings["teamAlerts"] == {"mlb:3": flags, "nhl:4": flags}
    assert set(settings["watchedGames"]) == {"nhl:123"}
    assert settings["recordMinutes"] == 93
    assert settings["volume"] == 0.81 and settings["rewindMinutes"] == 15
    assert "unmuteVolume" not in settings  # The muted desktop lost to the widget.
    assert settings["stationId"] == station and "private.invalid" not in json.dumps(settings)
    for key, preferred, rest in [
        ("favoriteTeams", ["nba:19", "mlb:3"], ["nhl:4", "nfl:2"]),
        ("favoriteStations", [station, "weei-fm"], ["wscr", "wbz-fm"]),
    ]:
        ids = settings[key]
        assert ids[:2] == preferred and sorted(ids[2:]) == sorted(rest), ids
    stations = read(target / "profile/stations.json")
    assert len(stations) == 2 and {s["id"] for s in stations} == {station, "custom-local"}
    winner, = [s for s in stations if s["id"] == station]
    assert winner["name"] == "Widget" and winner["url"] == "https://private.invalid/widget"

    metadata = snapshot(target / "backup/metadata")
    assert metadata and not any(b"unrelated-access-token" in data for data in metadata.values())
    for source, data in originals.items():
        if source.parent.name == "metadata-backups":
            # Rolling snapshots are private to their source library. The
            # migration captures the current index, not its deleted history.
            assert data not in metadata.values(), source
        elif source.suffix == ".json" and source.name != "shell.json":
            assert data in metadata.values(), source
    assert any(b"io.github.joega.yakker" in data for data in metadata.values())
    index = read(target / "dvr/recordings.json")
    schedule, = index["schedules"]
    assert not schedule["enabled"] and original["schedules"][0]["enabled"]
    parts = index["recordings"]
    assert len(parts) == 2 and {r["id"] for r in parts} == {r["id"] for r in original["recordings"]}
    second, = [r for r in parts if r.get("parentId")]
    assert second["parentId"] == next(r["id"] for r in parts if r != second)
    assert second["resumePosition"] == 0.25 and second["bookmarks"][0]["name"] == "Opening"
    clip, = index["clips"]
    assert clip["sourceRecordingId"] == second["id"]
    for row in parts + [clip]:
        path = Path(row["path"]) if row is clip else Path(row["folder"]) / row["filename"]
        assert target / "dvr" in path.parents
        source, = [p for p in originals if p.name == path.name]
        backup, = (target / "backup/audio").rglob(path.name)
        assert path.read_bytes() == backup.read_bytes() == originals[source]
        assert not (path.samefile(source) or backup.samefile(source) or backup.samefile(path))
    assert (target / "ready.json").is_file()
    return parts


def upgrade_game(previous, executable, library, mp3):
    """Recover a real, game-linked capture without inferring IDs for legacy audio."""
    game = "nhl:123"
    with stream(mp3.read_bytes()) as (url, connections):
        with helper(previous, library, strict=True) as old:
            old.dvr("settings", settings=dict(old.library["settings"], freeSpaceReserveBytes=0))
            now = dt.datetime.now(dt.timezone.utc)
            old.dvr("schedule", schedule=dict(
                kind="once", date=now.strftime("%Y-%m-%d"), timezone="UTC", enabled=True,
                startTime=now.strftime("%H:%M"), endTime=(now + dt.timedelta(minutes=4)).strftime("%H:%M"),
                gameId=game, stationId="custom-recovery", stationName="Loopback", streamUrl=url))
            old.wait(recording_ready)
            first, = old.library["recordings"]
            assert first["gameId"] == game
            old.kill()
        with helper(executable, library, strict=True) as candidate:
            candidate.wait(lambda reply: recording_ready(reply) and any(
                r["status"] == "recording" and r.get("growingFrames", 0) >= 48000
                for r in reply["library"]["recordings"]))
            resumed, = [r for r in candidate.library["recordings"] if r["status"] == "recording"]
            assert resumed["parentId"] == first["id"] and resumed["gameId"] == game
            # Only the candidate writes a bookmark while the file is growing.
            # The baseline must still read it after the new writer finalizes.
            candidate.dvr("playGrowing", kind="recording", id=resumed["id"], positionMs=0)
            candidate.wait(lambda r: r.get("savedId") == resumed["id"] and r["positionMs"] > 100)
            candidate.send("pause")
            candidate.dvr("bookmark", kind="recording", id=resumed["id"])
            marked, = [r for r in candidate.library["recordings"] if r["id"] == resumed["id"]]
            mark, = marked["bookmarks"]
            assert marked["status"] == "recording" and mark["id"] and mark["position"] > 0
            seconds = int(mark["position"])
            assert mark["name"] == f"{seconds // 60:02d}:{seconds % 60:02d}"
            candidate.send("stop")
            candidate.dvr("stopRecord", id=resumed["id"])
            if candidate.library["activeCount"]:
                candidate.wait(lambda reply: reply.get("library", {}).get("activeCount") == 0)
            saved, = [r for r in candidate.library["recordings"] if r["id"] == resumed["id"]]
            assert saved["bookmarks"] == [mark] and mark["position"] <= saved["durationSeconds"]
        for reader in (previous, executable):
            with helper(reader, library, strict=True) as player:
                parts = player.library["recordings"]
                assert {r["id"] for r in parts} == {first["id"], resumed["id"]}
                assert all(r["playable"] and r["gameId"] == game for r in parts)
                for row in parts:
                    assert row.get("bookmarks", []) == ([mark] if row["id"] == resumed["id"] else [])
                assert not player.library["activeCount"]
        assert connections == ["/radio.mp3", "/radio.mp3"]


def upgrade_stops(previous, executable, library, mp3):
    """Keep playable audio and Stop details across downgrade and reinstall."""
    expected = {}
    with stream(mp3.read_bytes()) as (url, connections):
        schedule = dict(stationId="custom-stops", stationName="Loopback", streamUrl=url)
        cases = [(previous, {}, "stopped by user"),
                 (executable, {"stopSource": "library"}, "stopped by user via Library"),
                 (executable, {"stopSource": "compact"}, "stopped by user via compact player")]
        for writer, fields, reason in cases:
            with helper(writer, library, strict=True) as player:
                if not expected:
                    player.dvr("settings", settings=dict(player.library["settings"], freeSpaceReserveBytes=0))
                player.dvr("record", durationMinutes=1, schedule=schedule)
                player.wait(recording_ready)
                active, = [r for r in player.library["recordings"] if r["status"] == "recording"]
                player.dvr("stopRecord", id=active["id"], **fields)
                if player.library["activeCount"]:
                    player.wait(lambda reply: reply.get("library", {}).get("activeCount") == 0)
                expected[active["id"]] = reason

        for reader in (previous, executable):
            with helper(reader, library, strict=True) as player:
                rows = player.library["recordings"]
                assert len(rows) == len(cases) and {r["id"]: r["reason"] for r in rows} == expected
                for row in rows:
                    assert row["status"] == "partial" and row["playable"]
                    player.dvr("playSaved", kind="recording", id=row["id"], positionMs=0)
                    player.wait(lambda reply: reply.get("savedId") == row["id"] and reply["positionMs"] > 100)
                    player.send("stop")
        assert len(connections) == len(cases)


def upgrade_library(previous, executable, library, parts):
    """Keep an enabled weekday rule and resume across upgrades in both directions."""
    second, = [r for r in parts if r.get("parentId")]
    # Stay well outside the capture window even at midnight or on weekends.
    start = dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=6)
    rule = dict(kind="weekly", weekdays=[1, 2, 3, 4, 5], timezone="UTC", enabled=True,
                startTime=start.strftime("%H:%M"), endTime=(start + dt.timedelta(hours=1)).strftime("%H:%M"),
                stationId="custom-recovery", stationName="Loopback", label="Weekday drive",
                preRollSeconds=120, postRollSeconds=300)
    index = read(library / "recordings.json")
    with helper(previous, library, strict=True) as old:
        settings = dict(old.library["settings"], concurrency=2, freeSpaceReserveBytes=0)
        old.dvr("settings", settings=settings)
        old.dvr("schedule", schedule=dict(rule, streamUrl=index["schedules"][0]["streamUrl"]))
        scheduled, = [s for s in old.library["schedules"] if s["enabled"]]
        assert all(scheduled[k] == v for k, v in rule.items())
        assert scheduled["nextCaptureStart"] and scheduled["nextCaptureEnd"]

    def check(player):
        state = player.library
        assert state["settings"] == settings and state["activeCount"] == 0
        assert len(state["schedules"]) == 2 and scheduled in state["schedules"]
        assert len(state["recordings"]) == 2 and all(r["playable"] for r in state["recordings"])
        assert state["clips"][0]["playable"]
        row, = [r for r in state["recordings"] if r["id"] == second["id"]]
        assert row["bookmarks"] == second["bookmarks"] and row["parentId"] == second["parentId"]
        return row

    def resume(player, row):
        player.dvr("playSaved", kind="recording", id=row["id"])
        first = player.wait(lambda r: r.get("savedId") == row["id"] and r["playing"])
        assert first["positionMs"] >= int(row["resumePosition"] * 1000) - 1
        if first["positionMs"] < 400:
            player.wait(lambda r: r.get("savedId") == row["id"] and r["positionMs"] >= 400)
        player.send("pause")

    with helper(executable, library, strict=True) as candidate:
        row = check(candidate)
        assert row["showResumeId"] == second["id"] and row["showResumePosition"] == 0.25
        resume(candidate, row)
    with helper(previous, library, strict=True) as rollback:
        saved = check(rollback)
        assert saved["resumePosition"] >= 0.4
        resume(rollback, saved)

    # The prior installation must be able to save the strict index while
    # preserving the exception. Only the candidate needs the forecast API.
    def upcoming(player):
        return [r for r in player.library["forecast"]["occurrences"]
                if r["scheduleId"] == scheduled["id"]]

    with helper(executable, library, strict=True) as candidate:
        windows = upcoming(candidate)
        assert len(windows) >= 2
        key = windows[0]["key"]
        candidate.dvr("skipAiring", id=scheduled["id"], occurrenceKey=key)
        assert upcoming(candidate)[0]["skipped"] and upcoming(candidate)[1:] == windows[1:]
    with helper(previous, library, strict=True) as rollback:
        assert rollback.library["available"] and not rollback.library["activeCount"]
        rollback.dvr("settings", settings=settings)
        assert read(library / "recordings.json")["seen"][key]
    with helper(executable, library, strict=True) as candidate:
        assert upcoming(candidate)[0]["skipped"]
        candidate.dvr("restoreAiring", id=scheduled["id"], occurrenceKey=key)
        assert not any(r.get("skipped") for r in upcoming(candidate))
        check(candidate)
    print("Verified one skipped weekly airing survives rollback and can be restored.")
    return read(library / "recordings.json")["recordings"]


def restore_library(previous, executable, root, target, parts):
    """Recover a truncated working index and reconnect one moved recording."""
    library = target / "dvr"
    index = library / "recordings.json"
    export = root / "Library backup.json"
    with helper(previous, library) as player:
        player.dvr("metadataExport", path=str(export))
    second, = [r for r in parts if r.get("parentId")]
    source = Path(second["folder"]) / second["filename"]
    moved = root / "Moved Montréal audio" / source.name
    moved.parent.mkdir()
    media = source.read_bytes()
    source.rename(moved)
    damaged = b'{"version":'
    index.write_bytes(damaged)
    with helper(executable, library) as player:
        assert not player.library["metadata"]["writable"] and player.library["activeCount"] == 0
        player.dvr("metadataPreview", path=str(export))
        preview = player.library["metadata"]["preview"]
        assert preview["recoveringCorruptIndex"] and preview["unavailableAudio"] == 1
        assert preview["recordings"] == 2 and preview["clips"] == preview["bookmarks"] == 1
        assert index.read_bytes() == damaged
        player.dvr("metadataRestore", token=preview["token"])
        assert player.library["metadata"]["writable"] and player.library["activeCount"] == 0
        assert any(p.read_bytes() == damaged for p in (library / "metadata-backups").glob("original-*"))
        player.dvr("locate", kind="recording", id=second["id"], path=str(moved))
    restored = read(index)
    assert len(restored["schedules"]) == 2 and not any(s["enabled"] for s in restored["schedules"])
    linked, = [r for r in restored["recordings"] if r["id"] == second["id"]]
    assert linked["parentId"] == second["parentId"] and linked["bookmarks"] == second["bookmarks"]
    assert linked["resumePosition"] == second["resumePosition"]
    assert Path(linked["folder"]) == moved.parent and moved.read_bytes() == media
    assert restored["clips"][0]["sourceRecordingId"] == second["id"]


def run(app, executable, mp3, root, previous_app=None):
    importer = previous_app or app
    previous = previous_app.with_name(executable.name) if previous_app else executable

    def cli(action, token=None, *, fail=False, radio="widget"):
        command = [importer, "--migration", action, "--workspace", root,
                   "--sports", "desktop", "--radio", radio]
        if token is not None:
            command += ["--token", token]
        result = subprocess.run(command, capture_output=True, timeout=30,
                                env=dict(os.environ, QT_QPA_PLATFORM="offscreen",
                                         SPORTS_TEST_HELPER=str(executable)))
        output = result.stdout + result.stderr
        assert b"private.invalid" not in output and b"unrelated-access-token" not in output
        assert (result.returncode != 0) == fail, (action, output)
        reply = json.loads(result.stderr if fail else result.stdout)
        assert isinstance(reply, dict)
        return reply

    widget = root / "legacy/yakker-widget"
    # Let the recorder create the shared widget folder with its private ACL
    # before writing the legacy station files alongside the recording index.
    original = recordings(widget, previous, mp3)
    station = profiles(root)
    originals = snapshot(root)
    report = cli("preview")
    token = report["token"]
    assert re.fullmatch("[0-9a-f]{64}", token)
    assert sum(bool(s["present"]) for s in report["sources"]) >= 5
    assert report["duplicates"] and "Team alerts mlb:3" in report["conflicts"]
    assert report["requiredBytes"] >= 2 * sum(r["bytes"] for r in original["recordings"])
    assert not report["active"] and report["ready"] and not report["staged"]
    assert snapshot(root / "legacy") == {
        p: data for p, data in originals.items() if root / "legacy" in p.parents}
    target = root / "data/imports" / token
    assert not target.exists()
    cli("activate", token, fail=True)
    cli("stage", token, fail=True, radio="desktop")
    if not previous_app:
        muted = cli("preview", radio="desktop")["token"]
        cli("stage", muted, radio="desktop")
        levels = read(root / "data/imports" / muted / "profile/profile.json")["settings"]
        assert levels["volume"] == 0 and levels["unmuteVolume"] == 0.33
    path = widget / "stations.json"
    write(path, [dict(read(path)[0], name="Changed after review")])
    cli("stage", token, fail=True)
    assert not target.exists()
    path.write_bytes(originals[path])
    assert cli("preview")["token"] == token
    cli("stage", token)
    cli("verify", token)
    cli("stage", token)
    parts = verify_files(target, station, original, originals)
    for copy in (target / "backup/metadata.json", target / "backup/audio/manifest.json",
                 target / "backup/metadata/yakker-widget/stations.json",
                 next((target / "backup/audio").rglob("*.opus"))):
        saved = copy.read_bytes()
        copy.write_bytes(b"changed")
        cli("verify", token, fail=True)
        cli("activate", token, fail=True)
        copy.write_bytes(saved)
    cli("verify", token)
    # A live preference change between staging and switching invalidates consent.
    profile = root / "config/live/profile.json"
    write(profile, dict(version=1, settings=dict(volume=0.1)))
    cli("activate", token, fail=True)
    profile.write_bytes(originals[profile])
    cli("activate", token)
    backup_before = snapshot(target / "backup")
    media_before = saved_audio(target / "dvr")
    assert len(media_before) == 3
    parts = upgrade_library(previous, executable, target / "dvr", parts)
    # The candidate stores settings beside the strict profile, leaving
    # previous installations able to open the same selected copy.
    catch_up = target / "profile/catch-up.json"
    retention = target / "profile/retention.json"
    scoreboard = target / "profile/scoreboard.json"
    write(scoreboard, dict(grid=True, pins=["nhl:123", "mlb:123"]))
    write(catch_up, dict(recordingNotifications=True, protectTeamGames=True,
                         matchups={"nhl:123": dict(league="nhl", a="nhl:3", b="nhl:6")}))
    write(retention, dict(days=30, keep=[parts[0]["id"]]))
    sidecars = {path: path.read_bytes() for path in (catch_up, retention, scoreboard)}
    assert cli("preview")["active"] == token
    assert all(path.read_bytes() == data for path, data in sidecars.items())
    # Pre-output-picker packages reject unknown preferences. Exercise the new
    # fields on the active copy, keeping the original profile downgrade-safe.
    outputs = dict(defaultDelayMs=600, rememberedOutputs=[
        dict(id="a" * 32, name="Headphones", delayMs=100),
        dict(id="cast-" + "b" * 32, name="Kitchen", delayMs=2300),
        dict(id="airplay-" + "c" * 32, name="Den", delayMs=4000, paired=True)])
    active = target / "profile/profile.json"
    current = read(active)
    current["settings"].update(outputs, alerts=True, alertHistory=dict(schemaVersion=1, fingerprints=[
        dict(fingerprint="nhl:123:start", seenAt=int(dt.datetime.now(dt.timezone.utc).timestamp()*1000))]))
    write(active, current)
    # The candidate inherits the previous installation's selected profile.
    importer = app
    profile_before = snapshot(target / "profile")
    # A second import now sees the same material in both the active copy and
    # the old widget. Deduplicate by identity even though audio paths changed.
    repeat = cli("preview")
    assert repeat["active"] == token and repeat["token"] != token
    assert repeat["schedules"] == report["schedules"] + 1
    for key in ("teams", "favorites", "stations", "watches", "recordings", "clips", "bookmarks"):
        assert repeat[key] == report[key], (key, repeat[key], report[key])
    cli("stage", repeat["token"])
    cli("verify", repeat["token"])
    staged = read(root / "data/imports" / repeat["token"] / "profile/profile.json")["settings"]
    # A newly staged copy must not start duplicate alerts. Opening the
    # existing selection must preserve its live switches and dedupe history.
    expected = dict(current["settings"], alerts=False)
    del expected["alertHistory"]
    assert staged == expected and read(active) == current
    assert cli("preview")["active"] == token
    restore_library(previous, executable, root, target, parts)
    with helper(executable, target / "dvr") as player:
        assert player.library["activeCount"] == 0
        for part in parts:
            player.dvr("playSaved", kind="recording", id=part["id"], positionMs=0)
            player.wait(lambda reply: reply.get("savedId") == part["id"] and reply["positionMs"] > 100)
            player.send("stop")
    cli("rollback", "0" * 64, fail=True)
    marker = root / "data" / "imports" / token / "dvr" / "login-recorder.enabled"
    marker.write_bytes(b"1\n")
    cli("rollback", token, fail=True)
    marker.unlink()
    cli("rollback", token)
    assert not cli("preview")["active"]
    if previous_app:
        importer = previous_app
        assert not cli("preview")["active"]
    assert saved_audio(target / "dvr") == media_before
    assert snapshot(target / "profile") == profile_before
    assert all(path.read_bytes() == data for path, data in sidecars.items())
    assert not any((profile.parent / path.name).exists() for path in sidecars)
    assert snapshot(target / "backup") == backup_before
    for path, data in originals.items():
        assert path.read_bytes() == data, path
    if previous_app:
        upgrade_stops(previous, executable, root / "Stop history", mp3)
        print("Verified saved playback and Stop reasons across rollback and reinstall.")
    upgrade_game(previous, executable, root / "Linked game", mp3)
    print("Verified an instant bookmark on the resumed game part through finalization and reopen.")
    print("Verified private scoreboard layout and cross-league pins across rollback.")
    print("Verified private recording preferences and linked recovery parts across rollback.")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Migration checks require Python assertions. Disable -O and PYTHONOPTIMIZE.")
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("app", "helper", "mp3"):
        parser.add_argument(arg, type=Path)
    parser.add_argument("--previous-app", type=Path, help="stage and activate using an earlier package")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="migration test ") as tmp:
        run(args.app.resolve(), args.helper.resolve(), args.mp3.resolve(), Path(tmp).resolve(),
            args.previous_app.resolve() if args.previous_app else None)
    print("Verified migration, output delays, weekday schedule, saved progress, recovery and rollback.")
