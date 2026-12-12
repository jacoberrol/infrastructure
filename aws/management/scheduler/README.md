# scheduler

Recurring tasks in AWS. EventBridge Scheduler runs one Lambda per task on a
cron or rate schedule, optionally between a start date and an end date. Tasks
report by email through the `scheduler-alerts` SNS topic. Failures alarm to
the same topic: a task raising an error or timing out, or an invocation that
couldn't be delivered after retries (dead-letter queue).

| Task | Schedule | Ends | Purpose |
|---|---|---|---|
| `tpap-watch` | daily 09:00 New York | 2027-06-30 | Email when HA supports TP-Link TPAP, so the kitchen switch's SmartThings stopgap can go (#28) |

## Adding a task

1. Create `tasks/<name>/handler.py` with `handler(event, context)`. Use the
   shared helpers:

   ```python
   import scheduler
   scheduler.notify("Subject", "Body")          # email
   scheduler.get_state("key") / set_state(...)  # SSM under /scheduler/<name>/
   scheduler.is_final_run()                     # last run before end_date
   scheduler.http_json(url)                     # stdlib HTTP GET
   ```

   Only the stdlib and boto3 (in the Lambda runtime) are available. A raised
   exception is fine: it shows up as an alarm email.
2. Add an entry to `local.tasks` in `tasks.tf`: `schedule`
   (`cron(min hour dom month dow year)` or `rate(1 day)`), `timezone`,
   optional `start_date`/`end_date` (RFC 3339 UTC), `timeout`, `enabled`.
3. Open a PR. The plan shows the new schedule, and merging applies it.

The task gets its own IAM role, which can only log, publish to the alerts topic,
and read and write its own SSM parameters. Give it more in `tasks.tf` if a task needs it.

## Testing

Locally, without AWS (prints notifications, keeps state in memory):

```
cd tasks/<name>
DRY_RUN=1 uv run --no-project --with boto3 python -c \
  'import sys; sys.path[:0]=[".", "../_common"]; import handler; print(handler.handler({}, None))'
```

Deployed, send a test message through the real topic:

```
aws lambda invoke --function-name scheduler-tpap-watch \
  --payload '{"test": true}' --cli-binary-format raw-in-base64-out /dev/stdout
```

## Notes

- The email subscription needs confirming once: AWS sends a "Subscription
  Confirmation" email after the first apply.
- After `end_date` the schedule stays in place but never fires. Remove the
  task from `tasks.tf` to clean up.
- Cost is effectively zero: a few Lambda invocations a day, one SNS topic,
  one SQS queue and two CloudWatch alarms per task (about $0.10/alarm/month).
