from hactl.sync import (filter_args, format_itemized, managed_names, parse_itemized,
                        split_itemized, timestamp_only)


def test_filter_ends_with_catch_all_exclude():
    args = filter_args()
    assert args[0] == "--exclude=.gitkeep"
    assert args[-1] == "--exclude=*"
    assert "--include=/packages/***" in args


def test_ha_version_is_pull_only():
    assert "--exclude=/.HA_VERSION" not in filter_args()
    push = filter_args(push=True)
    # rsync uses the first matching rule, so the exclude must precede the include
    assert push.index("--exclude=/.HA_VERSION") < push.index("--include=/.HA_VERSION")


def test_never_manages_device_only_paths():
    names = managed_names()
    for forbidden in ("secrets.yaml", ".storage", "www", "custom_components",
                      "config.alloy", "gtfs", "home-assistant_v2.db"):
        assert forbidden not in names


def test_managed_names_are_top_level():
    assert "packages" in managed_names()
    assert "configuration.yaml" in managed_names()
    assert all("/" not in n and "*" not in n for n in managed_names())


def test_parse_itemized():
    out = "\n".join([
        ".d..t.... ./",
        ".d..t.... themes/",
        ">f.st.... configuration.yaml",
        "cd+++++++ packages/",
        ">f+++++++ packages/media.yaml",
        "*deleting   old.yaml",
    ])
    assert parse_itemized(out) == [
        "configuration.yaml", "packages/", "packages/media.yaml", "old.yaml",
    ]


# Real `hactl diff` output (openrsync, 9-char flags) after a fresh checkout: every
# file's mtime differs, one file really changed, a directory is deleted.
MIXED = "\n".join([
    ".d..t.... ./",
    "*deleting blueprints/script/old.yaml",
    "*deleting blueprints/script/",
    ".f..t.... automations.yaml",
    ".f..t.... configuration.yaml",
    "<fcst.... packages/lighting.yaml",
    ".f..t.... packages/media.yaml",
    ".f..T.... packages/transit.yaml",
])


def test_timestamp_only():
    assert timestamp_only(".f..t....")
    assert timestamp_only(".f..T......")
    assert timestamp_only(".L..t....")
    assert not timestamp_only("<fcst....")   # content sent
    assert not timestamp_only(">f..t....")   # transfer, even with same size
    assert not timestamp_only(".f...p...")   # other attribute changed
    assert not timestamp_only(".f..tp...")
    assert not timestamp_only("*deleting")
    assert not timestamp_only("cd+++++++")


def test_parse_itemized_ignores_timestamp_only_files():
    assert parse_itemized(MIXED) == [
        "blueprints/script/old.yaml", "blueprints/script/", "packages/lighting.yaml",
    ]
    assert "configuration.yaml" not in parse_itemized(MIXED)


def test_split_itemized_counts_timestamp_only():
    lines, stamps = split_itemized(MIXED)
    assert stamps == 4
    assert lines == [
        "*deleting blueprints/script/old.yaml",
        "*deleting blueprints/script/",
        "<fcst.... packages/lighting.yaml",
    ]


def test_only_timestamps_means_no_changes():
    out = ".d..t.... ./\n.f..t.... configuration.yaml\n.f..t.... scenes.yaml"
    assert parse_itemized(out) == []
    assert format_itemized(out) == "(2 files differ only in timestamp)"


def test_format_itemized():
    assert format_itemized(MIXED, indent="  ") == "\n".join([
        "  *deleting blueprints/script/old.yaml",
        "  *deleting blueprints/script/",
        "  <fcst.... packages/lighting.yaml",
        "  (4 files differ only in timestamp)",
    ])
    assert format_itemized(".f..t.... a.yaml") == "(1 file differs only in timestamp)"
    assert format_itemized("") == ""
