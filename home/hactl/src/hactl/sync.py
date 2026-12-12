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
    "/streamline_templates/***",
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


def parse_itemized(output: str) -> list[str]:
    """Paths that rsync --itemize-changes reports as changed or deleted.

    Lines look like ">f.st...... packages/media.yaml", "cd+++++++++ packages/"
    or "*deleting   old.yaml". Directory-only attribute updates (".d...") are
    ignored, as is the root "./".
    """
    paths = []
    for line in output.splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) != 2:
            continue
        flags, path = parts
        if path == "./" or flags.startswith(".d"):
            continue
        paths.append(path)
    return paths
