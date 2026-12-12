"""Refresh the MTA Manhattan bus GTFS feed used by packages/transit.yaml.

Run by HA's shell_command (inside the Core container), so stdlib only and
well under shell_command's 60 s timeout. MTA replaces the feed every few
months and each one only covers its own service period, so without this the
sensor goes `unknown` once the feed on disk expires.

Prints one line and exits 0:
  updated <new end date>   new feed installed; the sqlite cache was deleted,
                           so HA must restart to rebuild it
  current <end date>       nothing newer (or the newer feed doesn't cover today yet)
Exits 1 with a message on any failure; the feed on disk is left untouched.
"""

import csv
import datetime
import io
import os
import sys
import urllib.request
import zipfile

URL = "https://rrgtfsfeeds.s3.amazonaws.com/gtfs_m.zip"
DIR = "/config/gtfs"
ZIP = os.path.join(DIR, "gtfs_m.zip")
DB = os.path.join(DIR, "gtfs_m.sqlite")
# The stops packages/transit.yaml uses; a feed without them is rejected.
STOPS = {"405565", "403620"}


def rows(z: zipfile.ZipFile, name: str):
    return csv.DictReader(io.TextIOWrapper(z.open(name), encoding="utf-8-sig"))


def span(z: zipfile.ZipFile) -> tuple[str, str]:
    """(earliest start_date, latest end_date) across the feed's services."""
    cal = list(rows(z, "calendar.txt"))
    return min(c["start_date"] for c in cal), max(c["end_date"] for c in cal)


def main() -> int:
    today = datetime.date.today().strftime("%Y%m%d")
    current_end = ""
    if os.path.exists(ZIP):
        try:
            with zipfile.ZipFile(ZIP) as z:
                current_end = span(z)[1]
        except (zipfile.BadZipFile, KeyError, ValueError):
            pass  # unreadable current feed: any valid new one wins

    tmp = ZIP + ".new"
    try:
        with urllib.request.urlopen(URL, timeout=40) as r, open(tmp, "wb") as f:
            while chunk := r.read(1 << 20):
                f.write(chunk)
        with zipfile.ZipFile(tmp) as z:
            start, end = span(z)
            missing = STOPS - {s["stop_id"] for s in rows(z, "stops.txt")}
    except Exception as e:  # noqa: BLE001 - report any failure, keep the old feed
        if os.path.exists(tmp):
            os.remove(tmp)
        print(f"error: {type(e).__name__}: {e}")
        return 1

    if missing:
        os.remove(tmp)
        print(f"error: new feed lacks stops {sorted(missing)}; update transit.yaml")
        return 1
    if end <= current_end or start > today:
        os.remove(tmp)
        print(f"current {current_end}")
        return 0

    os.replace(tmp, ZIP)
    for p in (DB, DB + "-journal"):
        if os.path.exists(p):
            os.remove(p)
    print(f"updated {end}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
