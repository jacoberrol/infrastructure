# Oliver's console user: read-only, and only once MFA is set up.
#
# He changes DNS through pull requests (aws/management/dns), not the console.
# This login exists so he can see and confirm what those changes created, and
# manage his own password and MFA devices.
#
# The console password is not managed here; it is whatever he last set.
#
# His write access to the downloads bucket is an extra inline policy on this
# group, managed in aws/management/downloads.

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

  # ReadOnlyAccess covers every service's read calls, including Route 53 and
  # his own IAM profile. ViewOnlyAccess was too thin for the console.
  policy_arns = [
    "arn:aws:iam::aws:policy/ReadOnlyAccess",
  ]
}

# Nothing attached directly to the user. This also removes the AWSDenyAll
# policy that disabled the account during the cleanup.
resource "aws_iam_user_policy_attachments_exclusive" "oliver" {
  user_name   = aws_iam_user.oliver.name
  policy_arns = []
}

locals {
  # What he may do to his own login.
  oliver_self_service_actions = [
    "iam:ChangePassword",
    "iam:CreateVirtualMFADevice",
    "iam:EnableMFADevice",
    "iam:ResyncMFADevice",
    "iam:DeactivateMFADevice",
    "iam:DeleteVirtualMFADevice",
  ]

  # Read calls the console's "Security credentials" page makes. Allowed even
  # before MFA so the page works well enough to register a device.
  oliver_profile_read_actions = [
    "iam:GetUser",
    "iam:GetLoginProfile",
    "iam:GetAccountPasswordPolicy",
    "iam:GetAccountSummary",
    "iam:ListAccountAliases",
    "iam:ListMFADevices",
    "iam:ListVirtualMFADevices",
    "iam:ListAccessKeys",
    "iam:ListSigningCertificates",
    "iam:ListSSHPublicKeys",
    "iam:ListServiceSpecificCredentials",
    "iam:ListUserTags",
  ]
}

data "aws_iam_policy_document" "oliver_guardrails" {
  statement {
    sid     = "ManageOwnPasswordAndMfa"
    actions = local.oliver_self_service_actions
    # Passkeys and security keys are authorised against the user ARN, so no
    # separate u2f resource is needed (and IAM rejects one).
    resources = [
      "arn:aws:iam::*:user/$${aws:username}",
      "arn:aws:iam::*:mfa/*",
    ]
  }

  # Until he signs in with MFA, everything except viewing his profile and
  # registering a device is denied.
  statement {
    sid    = "DenyEverythingElseWithoutMfa"
    effect = "Deny"
    not_actions = concat(
      ["iam:ChangePassword", "iam:CreateVirtualMFADevice", "iam:EnableMFADevice", "iam:ResyncMFADevice", "sts:GetSessionToken"],
      local.oliver_profile_read_actions,
    )
    resources = ["*"]

    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["false"]
    }
  }

  # Terraform state can hold sensitive values, so keep it out of the
  # otherwise account-wide read access.
  statement {
    sid       = "DenyReadingTerraformState"
    effect    = "Deny"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["arn:aws:s3:::tfstate-220580890051-us-east-1/*"]
  }
}

resource "aws_iam_group_policy" "oliver_guardrails" {
  name   = "require-mfa"
  group  = aws_iam_group.oliver.name
  policy = data.aws_iam_policy_document.oliver_guardrails.json
}

moved {
  from = aws_iam_group_policy.oliver_require_mfa
  to   = aws_iam_group_policy.oliver_guardrails
}
