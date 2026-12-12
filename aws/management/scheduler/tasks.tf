# Each task is a directory under tasks/ with a handler.py exposing
# handler(event, context), plus an entry here. tasks/_common/scheduler.py is
# packaged alongside every handler (import it as `scheduler`).
#
#   schedule    cron(...) or rate(...) (EventBridge Scheduler syntax)
#   timezone    IANA zone the cron expression is evaluated in
#   start_date  optional RFC 3339 UTC timestamp; no runs before it
#   end_date    optional RFC 3339 UTC timestamp; no runs after it. The task
#               sees it as SCHEDULE_END and can send a "final run" message.
#   timeout     Lambda timeout in seconds
#   enabled     false pauses the schedule without deleting anything
locals {
  tasks = {
    # Watches for TP-Link TPAP support reaching Home Assistant, so the
    # SmartThings stopgap for the kitchen switch can be removed (issue #28).
    "tpap-watch" = {
      description = "Email when a Home Assistant release supports TP-Link TPAP (kitchen switch stopgap, #28)"
      schedule    = "cron(0 9 * * ? *)"
      timezone    = "America/New_York"
      start_date  = null
      end_date    = "2027-06-30T13:00:00Z"
      timeout     = 60
      enabled     = true
    }
  }
}

data "archive_file" "task" {
  for_each    = local.tasks
  type        = "zip"
  output_path = "${path.module}/.build/${each.key}.zip"

  source {
    filename = "handler.py"
    content  = file("${path.module}/tasks/${each.key}/handler.py")
  }
  source {
    filename = "scheduler.py"
    content  = file("${path.module}/tasks/_common/scheduler.py")
  }
}

resource "aws_cloudwatch_log_group" "task" {
  for_each          = local.tasks
  name              = "/aws/lambda/${local.prefix}-${each.key}"
  retention_in_days = 90
}

resource "aws_iam_role" "task" {
  for_each = local.tasks
  name     = "${local.prefix}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Each task can log, publish to the alerts topic, and keep state in SSM
# under /scheduler/<task>/. Nothing else.
resource "aws_iam_role_policy" "task" {
  for_each = local.tasks
  name     = "task"
  role     = aws_iam_role.task[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.task[each.key].arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:PutParameter"]
        Resource = "arn:aws:ssm:${local.region}:${local.account_id}:parameter/${local.prefix}/${each.key}/*"
      },
    ]
  })
}

resource "aws_lambda_function" "task" {
  for_each         = local.tasks
  function_name    = "${local.prefix}-${each.key}"
  description      = each.value.description
  role             = aws_iam_role.task[each.key].arn
  runtime          = "python3.13"
  architectures    = ["arm64"]
  handler          = "handler.handler"
  filename         = data.archive_file.task[each.key].output_path
  source_code_hash = data.archive_file.task[each.key].output_base64sha256
  timeout          = each.value.timeout
  memory_size      = 128

  environment {
    variables = {
      TASK_NAME     = each.key
      ALERTS_TOPIC  = aws_sns_topic.alerts.arn
      STATE_PREFIX  = "/${local.prefix}/${each.key}/"
      SCHEDULE_END  = coalesce(each.value.end_date, "")
      SCHEDULE_EXPR = each.value.schedule
    }
  }

  depends_on = [aws_cloudwatch_log_group.task]
}

resource "aws_scheduler_schedule" "task" {
  for_each   = local.tasks
  name       = each.key
  group_name = aws_scheduler_schedule_group.tasks.name

  description                  = each.value.description
  schedule_expression          = each.value.schedule
  schedule_expression_timezone = each.value.timezone
  start_date                   = each.value.start_date
  end_date                     = each.value.end_date
  state                        = each.value.enabled ? "ENABLED" : "DISABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.task[each.key].arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ source = "schedule" })

    retry_policy {
      maximum_retry_attempts       = 3
      maximum_event_age_in_seconds = 3600
    }

    dead_letter_config {
      arn = aws_sqs_queue.dlq.arn
    }
  }
}

# Any task error (an uncaught exception, a timeout) emails the alerts topic.
resource "aws_cloudwatch_metric_alarm" "task_errors" {
  for_each            = local.tasks
  alarm_name          = "${local.prefix}-${each.key}-errors"
  alarm_description   = "Scheduled task ${each.key} failed. Logs: ${aws_cloudwatch_log_group.task[each.key].name}"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.task[each.key].function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}
