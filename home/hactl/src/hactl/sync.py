"""The single source of truth for what hactl syncs between git and /config.

Anything not matched by MANAGED is never read from or written to the device.
In particular: secrets.yaml, .storage/, databases, logs, www/ (owned by the
visualizer repo), custom_components/ (owned by HACS), gtfs/ (600MB of transit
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


def filter_args() -> list[str]:
    args = ["--exclude=.gitkeep"]
    args += [f"--include={p}" for p in MANAGED]
    args.append("--exclude=*")
    return args
