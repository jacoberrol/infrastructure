# Oliver's console user: view-only, and only once MFA is set up.
#
# He changes DNS through pull requests (aws/management/dns), not the console.
# This login exists so he can see and confirm what those changes created.
#
# The console password is not managed here; it is whatever he last set.

import {
  to = aws_iam_user.oliver
  id = "oliverj.aws"
}

import {
  to = aws_iam_group.oliver
  id = "OliverAwsAccess"
}

resource "aws_iam_user" "oliver" {
  name = "oliverj.aws"
}

resource "aws_iam_group" "oliver" {
  name = "OliverAwsAccess"
}

resource "aws_iam_user_group_membership" "oliver" {
  user   = aws_iam_user.oliver.name
  groups = [aws_iam_group.oliver.name]
}

# Exactly these managed policies on the group; anything else attached by hand
# is removed on the next apply.
resource "aws_iam_group_policy_attachments_exclusive" "oliver" {
  group_name = aws_iam_group.oliver.name

  policy_arns = [
    "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess",
    "arn:aws:iam::aws:policy/AmazonRoute53ReadOnlyAccess",
  ]
}

# Nothing attached directly to the user. This also removes the AWSDenyAll
# policy that disabled the account during the cleanup.
resource "aws_iam_user_policy_attachments_exclusive" "oliver" {
  user_name   = aws_iam_user.oliver.name
  policy_arns = []
}

data "aws_iam_policy_document" "require_mfa" {
  statement {
    sid = "ManageOwnPasswordAndMfa"
    actions = [
      "iam:ChangePassword",
      "iam:GetUser",
      "iam:CreateVirtualMFADevice",
      "iam:EnableMFADevice",
      "iam:ListMFADevices",
      "iam:ResyncMFADevice",
    ]
    resources = [
      "arn:aws:iam::*:user/$${aws:username}",
      "arn:aws:iam::*:mfa/*",
    ]
  }

  statement {
    sid = "ListForMfaSetup"
    actions = [
      "iam:GetAccountPasswordPolicy",
      "iam:ListVirtualMFADevices",
    ]
    resources = ["*"]
  }

  # Until he signs in with MFA, everything except setting MFA up is denied.
  statement {
    sid    = "DenyEverythingElseWithoutMfa"
    effect = "Deny"
    not_actions = [
      "iam:ChangePassword",
      "iam:GetUser",
      "iam:GetAccountPasswordPolicy",
      "iam:CreateVirtualMFADevice",
      "iam:EnableMFADevice",
      "iam:ListMFADevices",
      "iam:ListVirtualMFADevices",
      "iam:ResyncMFADevice",
      "sts:GetSessionToken",
    ]
    resources = ["*"]

    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["false"]
    }
  }
}

resource "aws_iam_group_policy" "oliver_require_mfa" {
  name   = "require-mfa"
  group  = aws_iam_group.oliver.name
  policy = data.aws_iam_policy_document.require_mfa.json
}
