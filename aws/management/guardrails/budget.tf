# The management account's budget, made by hand in 2019 and adopted as is.

import {
  provider = aws.adopted
  to       = aws_budgets_budget.monthly
  id       = "220580890051:Monthly Budget"
}

resource "aws_budgets_budget" "monthly" {
  provider = aws.adopted

  name              = "Monthly Budget"
  budget_type       = "COST"
  limit_amount      = "100.0"
  limit_unit        = "USD"
  time_unit         = "MONTHLY"
  time_period_start = "2019-05-01_00:00"
  time_period_end   = "2087-06-15_00:00"

  cost_types {
    include_credit             = true
    include_discount           = true
    include_other_subscription = true
    include_recurring          = true
    include_refund             = true
    include_subscription       = true
    include_support            = true
    include_tax                = true
    include_upfront            = true
    use_amortized              = false
    use_blended                = false
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  lifecycle {
    prevent_destroy = true
    # The address matches var.alert_email, but importing a block that holds a
    # sensitive value shows as an in-place update (sensitivity only). Ignore
    # it so adopting the budget changes nothing; drop this to manage alerts.
    ignore_changes = [notification]
  }
}
