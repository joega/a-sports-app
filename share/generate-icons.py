"""Regenerate the checked-in native icons after editing the SVG (requires rsvg-convert)."""
from pathlib import Path
from struct import pack
from subprocess import check_output

source = Path(__file__).with_name("a-sports-app.svg")
sizes = (16, 20, 24, 32, 40, 48, 64, 128, 256)
png = {size: check_output(["rsvg-convert", "-w", str(size), "-h", str(size), source])
       for size in (*sizes, 512, 1024)}

source.with_suffix(".png").write_bytes(png[256])

# Windows uses zero for 256 and stores an absolute offset for each PNG.
directory = pack("<HHH", 0, 1, len(sizes))
offset = len(directory) + 16 * len(sizes)
for size in sizes:
    directory += pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(png[size]), offset)
    offset += len(png[size])
source.with_suffix(".ico").write_bytes(directory + b"".join(png[size] for size in sizes))


def chunk(tag, data):
    return pack(">4sI", tag, len(data) + 8) + data


# Standard and Retina entries share renders at overlapping resolutions.
entries = {b"icp4": 16, b"icp5": 32, b"ic07": 128, b"ic08": 256, b"ic09": 512,
           b"ic11": 32, b"ic12": 64, b"ic13": 256, b"ic14": 512, b"ic10": 1024}
icons = b"".join(chunk(tag, png[size]) for tag, size in entries.items())
source.with_suffix(".icns").write_bytes(chunk(b"icns", icons))
