"""Summarize CTest groups without copying test output into the job summary."""

import math
import os
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET


def summary(report):
    rows = []
    for case in report.iter("testcase"):
        name = case.attrib["name"]
        if not re.fullmatch(r"[a-zA-Z0-9_.-]{1,100}", name):
            name = "unnamed"
        seconds = float(case.attrib["time"])
        if not math.isfinite(seconds) or seconds < 0:
            raise ValueError("Invalid CTest duration")
        if case.find("failure") is not None or case.find("error") is not None:
            result = "Failed"
        elif case.find("skipped") is not None or case.get("status") in ("disabled", "notrun"):
            result = "Skipped"
        elif case.get("status") == "run":
            result = "Passed"
        else:
            result = "Unknown"
        rows.append((result != "Failed", -seconds, name, result))
    if not rows:
        raise ValueError("Empty CTest report")
    lines = ["### Native test timings", "", "| Group | Result | Seconds |", "| --- | --- | ---: |"]
    for _, negative_time, name, result in sorted(rows):
        lines.append(f"| `{name}` | {result} | {-negative_time:.2f} |")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    table = summary(ET.parse(sys.argv[1]))
    print(table)
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as out:
            out.write(table)
