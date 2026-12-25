"""Audit bundled radio coverage offline with Python 3 and Node.js."""

import argparse
from collections import Counter, defaultdict
from datetime import date, datetime, timezone
import json
from pathlib import Path
import re
import subprocess


ROOT = Path(__file__).resolve().parents[1]
STATUSES = {"ok", "timeout", "unavailable", "unsupported", "restricted", "invalid", "helper-error"}


def inventory():
    # Read the QML catalogs using the same local loader as check-radio-coverage.
    result = subprocess.run(["node", ROOT / "scores/tests/radio-inventory.mjs"],
                            capture_output=True, check=True, timeout=20)
    return json.loads(result.stdout)


def stream_results(lines, stations):
    # Accept stdout from tools/check-stations.py or bin/check-stations.
    # Never copy a summary, diagnostic, unknown ID or unrecognized value.
    checks = {}
    for line in lines:
        fields = line.split()
        if len(fields) == 2 and fields[0] in stations and fields[1] in STATUSES:
            checks[fields[0]] = fields[1]
    if not checks:
        raise ValueError("No bundled station results")
    return checks


def audit(catalog, data, art, as_of, checks=None):
    ids = Counter(row["id"] for row in catalog)
    if not ids or not all(re.fullmatch(r"[a-z0-9-]+", key) for key in ids):
        raise ValueError("Invalid station inventory")
    broken = list(data["broken"])
    broken.extend(f"duplicate station {key}" for key, n in ids.items() if n > 1)
    generic = []
    for row in catalog:
        filename = row.get("artwork", "").split("/")[-1]
        if filename not in art:
            broken.append("missing artwork " + row["id"])
        elif filename == "radio.svg":
            generic.append(row["id"])

    picker = data["picker"]
    usual = data["teams"]
    valid = {}
    missing_usual = defaultdict(list)
    for team, station in usual.items():
        league = team.partition(":")[0]
        # College teams may come from the live slate outside the static picker.
        known_team = (league in picker and re.fullmatch(r"[a-z0-9.-]+:[0-9]+", team)
                      and ("college" in league or team in picker[league]))
        if station not in ids or not known_team:
            broken.append("team " + team)
            if known_team and station not in ids and re.fullmatch(r"[a-z0-9-]+", station):
                missing_usual[station].append(team)
        else:
            valid[team] = station

    lines = [f"Radio coverage on {as_of} UTC",
             f"{len(ids)} bundled stations, {len(valid)} usual team assignments, {data['aliases']} aliases",
             f"Generic artwork ({len(generic)}): " + (" ".join(sorted(generic)) or "none"),
             "", "League | Usual | Picker coverage | Missing picker teams"]
    for league, teams in picker.items():
        count = sum(team.startswith(league + ":") for team in valid)
        gaps = sorted(code for team, code in teams.items() if team not in valid)
        lines.append(f"{league} | {count} | {len(teams) - len(gaps)}/{len(teams)} | " + (" ".join(gaps) or "none"))

    for key, teams in sorted(missing_usual.items()):
        lines.append(f"Missing usual station {key}: " + " ".join(sorted(teams)))

    lines.extend(["", f"Dated assignments by team (UTC, one per published side): {len(data['dated'])}",
                  "Team | Total | Past | Next 30 days | Outside catalog | Last date | Schedule"])
    grouped = defaultdict(list)
    missing = defaultdict(list)
    upcoming = defaultdict(list)
    dated_only = set()
    for entry in data["dated"]:
        team, stamp, source = entry["team"], entry["utc"], entry["source"]
        if not re.fullmatch(r"[a-z0-9.-]+:[0-9]+", team) or not re.fullmatch(r"[A-Za-z]+[.]js", source):
            raise ValueError("Invalid dated assignment")
        if not stamp.endswith("Z"):
            broken.append("non-UTC assignment " + team)
            continue
        day = datetime.fromisoformat(stamp[:-1]).date()
        station = entry["station"]
        if station and station not in ids:
            broken.append("dated station " + team)
        bundled = station in ids
        grouped[team].append((day, source, bundled))
        if day < as_of:
            continue
        if bundled:
            upcoming[station].append(day)
            if team not in valid and team in picker.get(team.partition(":")[0], {}):
                dated_only.add(team)
        else:
            candidate = station or entry.get("missing", "")
            key = candidate if re.fullmatch(r"[a-z0-9-]+", candidate) else "unrecognized"
            missing[key].append((day, team))

    refresh = []
    for team, rows in sorted(grouped.items()):
        last, source, _ = max(rows)
        status = "expired" if last < as_of else "expiring" if (last - as_of).days < 30 else "current"
        past = sum(day < as_of for day, _, _ in rows)
        soon = sum(0 <= (day - as_of).days < 30 for day, _, _ in rows)
        outside = sum(not bundled for _, _, bundled in rows)
        lines.append(f"{team} | {len(rows)} | {past} | {soon} | {outside} | {last} | {status}")
        if status != "current":
            refresh.append((last, team, source, status))

    lines.extend(["", "Picker teams with future listings but no usual station: " + (" ".join(sorted(dated_only)) or "none"),
                  f"Refresh by last published date ({len(refresh)} team schedules, UTC)"])
    for last, team, source, status in sorted(refresh):
        fallback = valid.get(team, "none")
        lines.append(f"{last} {status} | {team} | ui/{source} | usual: {fallback}")

    lines.append(f"Upcoming listings outside the catalog ({sum(map(len, missing.values()))} sides)")
    if missing:
        lines.append("First date | Station | Sides | Teams")
    for key, rows in sorted(missing.items(), key=lambda item: (min(item[1])[0], item[0])):
        teams = " ".join(sorted({team for _, team in rows}))
        lines.append(f"{min(rows)[0]} | {key} | {len(rows)} | {teams}")

    lines.extend(["", f"Broken mappings or assets: {len(broken)}"])
    lines.extend(problem if re.fullmatch(r"[A-Za-z0-9 +:._-]+", problem) else "invalid mapping key"
                 for problem in sorted(broken))
    if checks is not None:
        results = stream_results(checks, ids)
        lines.append(f"Saved stream checks: {len(results)}/{len(ids)} bundled stations (last result per ID)")
        for status, count in sorted(Counter(results.values()).items()):
            names = sorted(key for key, value in results.items() if value == status)
            lines.append(f"{status}: {count}" + (" " + " ".join(names) if status != "ok" else ""))
        affected = Counter(valid.values())
        # Saved results have no timestamp. Prioritize a recheck without
        # treating a historical failure as a current outage.
        priorities = []
        for station, status in results.items():
            if status == "ok":
                continue
            soon = [day for day in upcoming[station] if (day - as_of).days < 30]
            priorities.append((min(soon, default=date.max), -len(soon), -affected[station], station))
        if priorities:
            lines.append("Recheck saved failures | Next date | Next 30 days | Usual teams")
            for first, count, team_count, station in sorted(priorities):
                lines.append(f"{station} | {first if count else 'none'} | {-count} | {-team_count}")
    else:
        lines.append("Stream reachability: not checked")
    return "\n".join(lines), bool(broken)


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Exit 1 for broken mappings or assets, 2 for invalid inputs. Picker gaps, generic artwork, "
        "expired schedules and saved stream failures are informational. Reachability cannot establish carriage."))
    parser.add_argument("--as-of", type=date.fromisoformat, default=datetime.now(timezone.utc).date(),
                        help="UTC calendar date YYYY-MM-DD (default today). Expiring means the final "
                             "listing falls within 30 days, counting the given date as day one.")
    parser.add_argument("--checks", type=Path, help="Saved stdout from tools/check-stations.py or bin/check-stations. "
                        "Failures are ranked by next listing within 30 days, then assignment counts. "
                        "No network checks are run. Only known bundled IDs and statuses are read.")
    args = parser.parse_args()
    try:
        catalog = json.loads((ROOT / "audio/stations.json").read_text(encoding="utf-8"))
        art = {path.name for path in (ROOT / "assets/stations").iterdir() if path.is_file()}
        checks = args.checks.read_text(encoding="utf-8").splitlines() if args.checks else None
        report, broken = audit(catalog, inventory(), art, args.as_of, checks)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        parser.error("Cannot audit inputs. Check Node.js, bundled catalogs and any saved station results.")
    print(report)
    return int(broken)


if __name__ == "__main__":
    raise SystemExit(main())
