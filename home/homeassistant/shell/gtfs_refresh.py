"""Refresh the MTA Manhattan bus GTFS feed used by packages/transit.yaml.

Run by HA's shell_command (inside the Core container), so stdlib only and
well under shell_command's 60 s timeout. MTA replaces the feed every few
months and each one only covers its own service period, so without this the
sensor goes `unknown` once the feed on disk expires.

The full Manhattan feed has ~1.2M stop_times rows, which the gtfs integration
turns into a ~600 MB sqlite database. The sensor only needs the routes in
ROUTES, so the feed is cut down to those before it's installed: same GTFS
files, just the matching routes, trips, stop_times, stops and shapes. To track
another route, add it to ROUTES (and its stops to STOPS) along with the sensor
in transit.yaml; the next run reinstalls the feed because the route set changed.

Prints one line and exits 0:
  updated <new end date>   feed installed; the sqlite cache was deleted,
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
# Routes the transit sensors use, and the stops they need on those routes.
# A feed in which these routes don't serve these stops is rejected.
ROUTES = {"M57"}
STOPS = {"405565", "403620"}


def reader(z: zipfile.ZipFile, name: str):
    """(header, csv.reader over the remaining rows) for one feed file."""
    r = csv.reader(io.TextIOWrapper(z.open(name), encoding="utf-8-sig", newline=""))
    return next(r), r


def column(z: zipfile.ZipFile, name: str, col: str) -> set[str]:
    header, r = reader(z, name)
    i = header.index(col)
    return {row[i] for row in r if row}


def span(z: zipfile.ZipFile) -> tuple[str, str]:
    """(earliest start_date, latest end_date) across the feed's services."""
    header, r = reader(z, "calendar.txt")
    s, e = header.index("start_date"), header.index("end_date")
    cal = [row for row in r if row]
    return min(c[s] for c in cal), max(c[e] for c in cal)


def copy_filtered(src: zipfile.ZipFile, dst: zipfile.ZipFile, name: str,
                  col: str | None = None, keep: set[str] | None = None,
                  collect: tuple[str, ...] = ()) -> dict[str, set[str]]:
    """Copy one file, keeping rows whose `col` is in `keep` (all rows if col is
    None). Returns {column: values in the kept rows} for each `collect` column
    present in the file."""
    header, r = reader(src, name)
    ki = header.index(col) if col else None
    cols = {c: header.index(c) for c in collect if c in header}
    seen: dict[str, set[str]] = {c: set() for c in cols}
    out = io.StringIO()
    w = csv.writer(out, lineterminator="\n")
    w.writerow(header)
    for row in r:
        if row and (ki is None or row[ki] in keep):
            w.writerow(row)
            for c, i in cols.items():
                if row[i]:
                    seen[c].add(row[i])
    dst.writestr(name, out.getvalue(), compress_type=zipfile.ZIP_DEFLATED)
    return seen


def filter_feed(src_path: str, dst_path: str) -> None:
    """Write a copy of the feed with only ROUTES; raise if STOPS aren't served."""
    with zipfile.ZipFile(src_path) as src, zipfile.ZipFile(dst_path, "w") as dst:
        names = set(src.namelist())
        copy_filtered(src, dst, "routes.txt", "route_id", ROUTES)
        kept = copy_filtered(src, dst, "trips.txt", "route_id", ROUTES,
                             collect=("trip_id", "shape_id"))
        stops = copy_filtered(src, dst, "stop_times.txt", "trip_id", kept["trip_id"],
                              collect=("stop_id",))["stop_id"]
        missing = STOPS - stops
        if missing:
            raise ValueError(f"routes {sorted(ROUTES)} don't serve stops {sorted(missing)}")
        copy_filtered(src, dst, "stops.txt", "stop_id", stops)
        if "shapes.txt" in names:
            copy_filtered(src, dst, "shapes.txt", "shape_id", kept.get("shape_id", set()))
        for name in sorted(names - {"routes.txt", "trips.txt", "stop_times.txt",
                                    "stops.txt", "shapes.txt"}):
            copy_filtered(src, dst, name)  # agency, calendar*, feed_info: small


def main() -> int:
    force = "--force" in sys.argv[1:]
    today = datetime.date.today().strftime("%Y%m%d")
    current_end, current_routes = "", set()
    if os.path.exists(ZIP):
        try:
            with zipfile.ZipFile(ZIP) as z:
                current_end = span(z)[1]
                current_routes = column(z, "routes.txt", "route_id")
        except (zipfile.BadZipFile, KeyError, ValueError, StopIteration):
            pass  # unreadable current feed: any valid new one wins

    dl, tmp = ZIP + ".download", ZIP + ".new"
    try:
        with urllib.request.urlopen(URL, timeout=30) as r, open(dl, "wb") as f:
            while chunk := r.read(1 << 20):
                f.write(chunk)
        with zipfile.ZipFile(dl) as z:
            start, end = span(z)
        # A feed that doesn't cover today yet is never installed. Otherwise
        # reinstall when it's newer, or when the route set on disk differs
        # (the full feed is there, or ROUTES was edited).
        newer = end > current_end or current_routes != ROUTES or force
        if start > today or not newer:
            print(f"current {current_end}")
            return 0
        filter_feed(dl, tmp)
    except Exception as e:  # noqa: BLE001 - report any failure, keep the old feed
        if os.path.exists(tmp):
            os.remove(tmp)
        print(f"error: {type(e).__name__}: {e}")
        return 1
    finally:
        if os.path.exists(dl):
            os.remove(dl)

    os.replace(tmp, ZIP)
    for p in (DB, DB + "-journal"):
        if os.path.exists(p):
            os.remove(p)
    print(f"updated {end}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
