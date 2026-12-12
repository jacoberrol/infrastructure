"""Watch for TP-Link TPAP support reaching Home Assistant (issue #28).

The kitchen HS200 moved to the TPAP auth scheme on firmware 1.4.0, which
python-kasa (and so HA's tplink integration) doesn't support yet. It runs on
a SmartThings stopgap until it does. Emails once per milestone:

1. heads-up: the python-kasa TPAP PR merged upstream
2. action:   HA's latest stable release pins a python-kasa with TPAP, so
             upgrade HA, re-add the switch via tplink and drop SmartThings
3. give up:  the schedule's last run with no support yet

Invoke with {"test": true} to send a test email.
"""

import re

import scheduler

HA_LATEST = "https://api.github.com/repos/home-assistant/core/releases/latest"
HA_MANIFEST = "https://raw.githubusercontent.com/home-assistant/core/{tag}/homeassistant/components/tplink/manifest.json"
KASA_PR = "https://api.github.com/repos/python-kasa/python-kasa/pulls/1592"
KASA_DEVICECONFIG = "https://raw.githubusercontent.com/python-kasa/python-kasa/{version}/kasa/deviceconfig.py"
KASA_TRANSPORTS = "https://api.github.com/repos/python-kasa/python-kasa/contents/kasa/transports?ref={version}"

UNWIND = """\
To remove the stopgap:
1. Upgrade Home Assistant to {ha} or later.
2. Settings > Devices & services > TP-Link: delete the kitchen switch entry and
   re-add it (it should be discovered with TPAP).
3. Remove the SmartThings kitchen switch, and give the tplink entity the id
   switch.kitchen_switch again.
4. Verify: home/sense/light_check.py switch.kitchen_switch
5. Close issue #28, and remove the tpap-watch task from aws/management/scheduler.
"""


def kasa_version_for(ha_tag: str) -> str:
    reqs = scheduler.http_json(HA_MANIFEST.format(tag=ha_tag))["requirements"]
    for r in reqs:
        m = re.match(r"python-kasa(?:\[[^]]*\])?==(\S+)", r)
        if m:
            return m.group(1)
    raise RuntimeError(f"no python-kasa pin in HA {ha_tag} tplink manifest: {reqs}")


def kasa_supports_tpap(version: str) -> bool:
    """TPAP is in a python-kasa version if it has a TPAP transport or enum value."""
    transports = [f["name"] for f in scheduler.http_json(KASA_TRANSPORTS.format(version=version))]
    if any("tpap" in name.lower() for name in transports):
        return True
    src = scheduler.http_get(KASA_DEVICECONFIG.format(version=version)).decode()
    return re.search(r'=\s*"TPAP"', src) is not None


def handler(event, context):
    if (event or {}).get("test"):
        scheduler.notify("Test message", "The tpap-watch task can reach you. No action needed.")
        return {"result": "test sent"}

    ha = scheduler.http_json(HA_LATEST)["tag_name"]
    kasa = kasa_version_for(ha)
    supported = kasa_supports_tpap(kasa)
    pr = scheduler.http_json(KASA_PR)
    status = {"ha": ha, "python_kasa": kasa, "tpap": supported, "pr_merged": pr.get("merged", False)}
    print(status)

    if supported:
        if scheduler.get_state("notified-ha") != ha:
            scheduler.notify(
                f"TPAP support is in Home Assistant {ha}",
                f"Home Assistant {ha} pins python-kasa {kasa}, which supports TPAP.\n\n"
                + UNWIND.format(ha=ha),
            )
            scheduler.set_state("notified-ha", ha)
        return status

    if status["pr_merged"] and scheduler.get_state("notified-pr") != "yes":
        scheduler.notify(
            "TPAP merged in python-kasa (not in HA yet)",
            f"{pr['html_url']} has merged. It still needs a python-kasa release and an "
            f"HA release that pins it (latest HA {ha} pins {kasa}). No action needed; "
            "you'll get another email when it lands in HA.",
        )
        scheduler.set_state("notified-pr", "yes")

    if scheduler.is_final_run():
        scheduler.notify(
            "Watch ending: TPAP still not in Home Assistant",
            f"Latest HA {ha} pins python-kasa {kasa}, still without TPAP "
            f"(PR merged: {status['pr_merged']}). This is the last scheduled check.\n\n"
            "Options: replace the kitchen switch (e.g. a Zigbee switch on the existing "
            "coordinator) and drop the SmartThings stopgap, or extend end_date for "
            "tpap-watch in aws/management/scheduler/tasks.tf. See issue #28.",
        )
    return status
