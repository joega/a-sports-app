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
    for team, station in usual.items():
        league = team.partition(":")[0]
        # College teams may come from the live slate outside the static picker.
        if (station not in ids or league not in picker or not re.fullmatch(r"[a-z0-9.-]+:[0-9]+", team)
                or ("college" not in league and team not in picker[league])):
            broken.append("team " + team)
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

    lines.extend(["", f"Dated assignments by team (UTC, one per published side): {len(data['dated'])}",
                  "Team | Total | Past | Next 30 days | Outside catalog | Last date | Schedule"])
    grouped = defaultdict(list)
    for entry in data["dated"]:
        stamp = entry["utc"]
        if not stamp.endswith("Z"):
            broken.append("non-UTC assignment " + entry["team"])
            continue
        day = datetime.fromisoformat(stamp[:-1]).date()
        grouped[entry["team"]].append((day, entry["bundled"]))
    for team, rows in sorted(grouped.items()):
        last = max(day for day, _ in rows)
        status = "expired" if last < as_of else "expiring" if (last - as_of).days < 30 else "current"
        past = sum(day < as_of for day, _ in rows)
        soon = sum(0 <= (day - as_of).days < 30 for day, _ in rows)
        outside = sum(not bundled for _, bundled in rows)
        lines.append(f"{team} | {len(rows)} | {past} | {soon} | {outside} | {last} | {status}")

    lines.extend(["", f"Broken mappings or assets: {len(broken)}"])
    lines.extend(problem if re.fullmatch(r"[A-Za-z0-9 +:._-]+", problem) else "invalid mapping key"
                 for problem in sorted(broken))
    if checks is not None:
        results = stream_results(checks, ids)
        lines.append(f"Saved stream checks: {len(results)}/{len(ids)} bundled stations (last result per ID)")
        for status, count in sorted(Counter(results.values()).items()):
            names = sorted(key for key, value in results.items() if value == status)
            lines.append(f"{status}: {count}" + (" " + " ".join(names) if status != "ok" else ""))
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
