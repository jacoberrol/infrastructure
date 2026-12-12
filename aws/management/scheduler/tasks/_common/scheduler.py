"""Helpers shared by every scheduled task (packaged next to each handler.py).

    import scheduler
    scheduler.notify("Subject", "Body")
    last = scheduler.get_state("notified")      # None if never set
    scheduler.set_state("notified", "2027.1.0")
    if scheduler.is_final_run(): ...
    data = scheduler.http_json("https://...")

Configuration comes from environment variables set in tasks.tf.
"""

import datetime as dt
import json
import os
import urllib.request

import boto3

TASK = os.environ.get("TASK_NAME", "local")
TOPIC = os.environ.get("ALERTS_TOPIC")
STATE_PREFIX = os.environ.get("STATE_PREFIX", f"/scheduler/{TASK}/")
SCHEDULE_END = os.environ.get("SCHEDULE_END", "")
SCHEDULE_EXPR = os.environ.get("SCHEDULE_EXPR", "")

# Running outside Lambda with DRY_RUN=1 prints instead of touching AWS.
DRY_RUN = os.environ.get("DRY_RUN") == "1"
_state: dict[str, str] = {}

USER_AGENT = "infrastructure-scheduler/1.0"


def notify(subject: str, body: str) -> None:
    """Email the alerts topic. Subject is prefixed with the task name."""
    subject = f"[{TASK}] {subject}"[:100]  # SNS subject limit
    if DRY_RUN:
        print(f"NOTIFY {subject}\n{body}")
        return
    boto3.client("sns").publish(TopicArn=TOPIC, Subject=subject, Message=body)


def get_state(key: str) -> str | None:
    if DRY_RUN:
        return _state.get(key)
    ssm = boto3.client("ssm")
    try:
        return ssm.get_parameter(Name=STATE_PREFIX + key)["Parameter"]["Value"]
    except ssm.exceptions.ParameterNotFound:
        return None


def set_state(key: str, value: str) -> None:
    if DRY_RUN:
        _state[key] = value
        return
    boto3.client("ssm").put_parameter(Name=STATE_PREFIX + key, Value=value, Type="String", Overwrite=True)


def is_final_run(now: dt.datetime | None = None) -> bool:
    """True if this is the last run before the schedule's end date.

    Assumes a daily-or-more-frequent schedule: "final" means the end date is
    less than 24 hours away.
    """
    if not SCHEDULE_END:
        return False
    end = dt.datetime.fromisoformat(SCHEDULE_END.replace("Z", "+00:00"))
    now = now or dt.datetime.now(dt.UTC)
    return end - now <= dt.timedelta(hours=24)


def http_get(url: str, timeout: int = 20) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def http_json(url: str, timeout: int = 20):
    return json.loads(http_get(url, timeout))
