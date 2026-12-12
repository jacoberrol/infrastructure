from hactl.sync import filter_args, managed_names, parse_itemized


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
