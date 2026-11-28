# Cross-account access into jake-ml-lab.
#
# Applies hop in through OrganizationAccountAccessRole (admin, trusted by this
# account). Plans need a read-only equivalent, created here.

variable "assume_role_arn" {
  description = "Role in jake-ml-lab that Terraform assumes from the management account. CI plans override this with the read-only role."
  type        = string
  default     = "arn:aws:iam::141353495183:role/OrganizationAccountAccessRole"
}

provider "aws" {
  alias               = "ml_lab"
  region              = "us-east-1"
  allowed_account_ids = ["141353495183"]

  assume_role {
    role_arn = var.assume_role_arn
  }

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "bootstrap"
      repo       = var.github_repo
    }
  }
}

data "aws_iam_policy_document" "assume_plan_ml_lab" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.plan.arn]
    }
  }
}

resource "aws_iam_role" "plan_ml_lab" {
  provider = aws.ml_lab

  name                 = "terraform-plan"
  description          = "Assumed by the management account's terraform-plan role to plan against this account."
  assume_role_policy   = data.aws_iam_policy_document.assume_plan_ml_lab.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_ml_lab_readonly" {
  provider = aws.ml_lab

  role       = aws_iam_role.plan_ml_lab.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "plan_assume_members" {
  statement {
    sid       = "AssumeReadOnlyInMemberAccounts"
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.plan_ml_lab.arn]
  }
}

resource "aws_iam_role_policy" "plan_assume_members" {
  name   = "assume-member-plan-roles"
  role   = aws_iam_role.plan.name
  policy = data.aws_iam_policy_document.plan_assume_members.json
}
