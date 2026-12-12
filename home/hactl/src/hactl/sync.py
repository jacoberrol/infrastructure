"""The single source of truth for what hactl syncs between git and /config.

Anything not matched by MANAGED is never read from or written to the device.
In particular: secrets.yaml, .storage/, databases, logs, www/ (static files,
not managed here), custom_components/ (owned by HACS), gtfs/ (600MB of transit
data) and config.alloy (contains plaintext credentials).
"""

# rsync include patterns, relative to /config. A trailing "/***" means the
# directory and everything under it.
MANAGED = [
    "/.HA_VERSION",
    "/configuration.yaml",
    "/automations.yaml",
    "/scripts.yaml",
    "/scenes.yaml",
    "/packages/***",
    "/blueprints/***",
    "/themes/***",
    "/shell/***",
]

# Git-only files living next to the managed ones (secrets.example.yaml,
# custom_components.txt, .gitkeep) fall through to the final "*" exclude, so
# rsync neither uploads them nor deletes them on pull.


# Written by HA itself: pulled into git (it pins the version `hactl check`
# uses) but never pushed back.
PULL_ONLY = ["/.HA_VERSION"]


def filter_args(push: bool = False) -> list[str]:
    args = ["--exclude=.gitkeep"]
    if push:
        args += [f"--exclude={p}" for p in PULL_ONLY]
    args += [f"--include={p}" for p in MANAGED]
    args.append("--exclude=*")
    return args


def managed_names() -> list[str]:
    """Top-level names under /config that hactl owns (for backup and restore)."""
    return [p.strip("/").removesuffix("/***") for p in MANAGED]


def timestamp_only(flags: str) -> bool:
    """True for an itemize string where nothing but the modification time
    differs, e.g. ".f..t....". The leading "." means rsync sends no data (with
    --checksum the contents are identical); "t"/"T" is the only attribute change.
    """
    return flags[:1] == "." and set(flags[2:]) <= {".", "t", "T"}


def split_itemized(output: str) -> tuple[list[str], int]:
    """Split rsync --itemize-changes output into the lines that matter and a
    count of files that differ only in timestamp.

    Lines look like ">f.st...... packages/media.yaml", "cd+++++++++ packages/",
    ".f..t.... scenes.yaml" or "*deleting   old.yaml". Kept: content changes,
    creations and deletions. Counted but dropped: timestamp-only file updates.
    Dropped silently: directory attribute updates (".d...") and the root "./".
    """
    lines, stamps = [], 0
    for line in output.splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) != 2:
            continue
        flags, path = parts
        if path == "./" or flags.startswith(".d"):
            continue
        if timestamp_only(flags):
            stamps += 1
            continue
        lines.append(line)
    return lines, stamps


def parse_itemized(output: str) -> list[str]:
    """Paths that rsync --itemize-changes reports as really changed, created
    or deleted (see split_itemized)."""
    return [line.split(maxsplit=1)[1] for line in split_itemized(output)[0]]


def format_itemized(output: str, indent: str = "") -> str:
    """The lines that matter, plus a one-line summary of timestamp-only files."""
    lines, stamps = split_itemized(output)
    out = [f"{indent}{line}" for line in lines]
    if stamps:
        noun = "file differs" if stamps == 1 else "files differ"
        out.append(f"{indent}({stamps} {noun} only in timestamp)")
    return "\n".join(out)
