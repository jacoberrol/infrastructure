terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-220580890051-us-east-1"
    key          = "aws/management/scheduler/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Recurring tasks: EventBridge Scheduler invokes one Lambda per task on a
# cron/rate schedule, optionally bounded by start and end dates. Tasks report
# by publishing to an SNS topic that emails alert_email; failures (Lambda
# errors, invocations that exhaust their retries) alarm to the same topic.
#
# Tasks are declared in tasks.tf. See README.md for adding one.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "scheduler"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

variable "alert_email" {
  description = "Address task messages and alarms go to. No default: this repo is public. CI sets TF_VAR_alert_email from a secret."
  type        = string
  sensitive   = true
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  prefix     = "scheduler"
}

# ---------- Alerts ----------

# Not KMS-encrypted: CloudWatch alarms can't publish to a topic encrypted
# with the AWS-managed SNS key, and messages carry nothing sensitive.
resource "aws_sns_topic" "alerts" {
  name = "${local.prefix}-alerts"
}

# Email subscriptions start as "pending confirmation": click the link in the
# AWS email once after the first apply (and again if the address changes).
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------- Dead-letter queue ----------

# Invocations EventBridge Scheduler couldn't deliver after its retries.
resource "aws_sqs_queue" "dlq" {
  name                      = "${local.prefix}-dlq"
  message_retention_seconds = 1209600 # 14 days, the maximum
  sqs_managed_sse_enabled   = true
}

resource "aws_cloudwatch_metric_alarm" "dlq" {
  alarm_name          = "${local.prefix}-dlq-not-empty"
  alarm_description   = "A scheduled task invocation could not be delivered. Inspect the ${aws_sqs_queue.dlq.name} queue."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.dlq.name }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}

# ---------- Scheduler -> Lambda ----------

resource "aws_scheduler_schedule_group" "tasks" {
  name = local.prefix
}

resource "aws_iam_role" "scheduler" {
  name = "${local.prefix}-invoke"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "invoke-tasks"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = [for f in aws_lambda_function.task : f.arn]
      },
      {
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.dlq.arn
      },
    ]
  })
}
