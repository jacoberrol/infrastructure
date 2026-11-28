# DNS-only apply
#
# DNS changes merge without an infra-owner review, so they get their own
# role that can only change records in the listed zones and write the DNS
# stack's state. Everything else goes through terraform-apply.

variable "dns_zone_ids" {
  description = "Route 53 hosted zones the DNS-only apply role may change."
  type        = list(string)
  default = [
    "Z3KSZF5UQKXK56",       # oliverj.io
    "Z07934493FDLZPNLCLMJ", # oliverj.network
  ]
}

variable "dns_environment" {
  description = "GitHub Actions environment for DNS-only applies. No required reviewers; restrict it to the main branch."
  type        = string
  default     = "dns"
}

variable "dns_state_prefix" {
  description = "State key prefix the DNS-only apply role may write."
  type        = string
  default     = "aws/management/dns/"
}

data "aws_iam_policy_document" "assume_apply_dns" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${var.github_oidc_subject_prefix}:environment:${var.dns_environment}"]
    }
  }
}

resource "aws_iam_role" "apply_dns" {
  name                 = "terraform-apply-dns"
  description          = "Assumed by GitHub Actions to apply the DNS stack only."
  assume_role_policy   = data.aws_iam_policy_document.assume_apply_dns.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "apply_dns" {
  statement {
    sid = "ChangeRecordsInManagedZones"
    actions = [
      "route53:ChangeResourceRecordSets",
      "route53:ListResourceRecordSets",
      "route53:GetHostedZone",
      "route53:ListTagsForResource",
    ]
    resources = [for id in var.dns_zone_ids : "arn:aws:route53:::hostedzone/${id}"]
  }

  statement {
    sid       = "ReadChangeStatus"
    actions   = ["route53:GetChange"]
    resources = ["arn:aws:route53:::change/*"]
  }

  statement {
    sid       = "ListZones"
    actions   = ["route53:ListHostedZones", "route53:ListHostedZonesByName"]
    resources = ["*"]
  }

  statement {
    sid       = "ListDnsState"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${var.dns_state_prefix}*"]
    }
  }

  statement {
    sid       = "ReadWriteDnsState"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/${var.dns_state_prefix}*"]
  }
}

resource "aws_iam_role_policy" "apply_dns" {
  name   = "dns-only"
  role   = aws_iam_role.apply_dns.name
  policy = data.aws_iam_policy_document.apply_dns.json
}

output "apply_dns_role_arn" {
  value = aws_iam_role.apply_dns.arn
}
