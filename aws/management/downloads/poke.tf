# CI publishing for the Poke iOS app (OliverJ-io/poke, issue #28).
#
# The repo's "iOS build" workflow assumes this role through GitHub OIDC and
# uploads each build under poke/: a versioned .ipa that is never
# overwritten, plus the install page and manifest, which it then invalidates
# on the distribution. Nothing outside poke/ is writable.
#
# Only jobs in the repo's "downloads" environment can assume it. Limit that
# environment to the main branch in the poke repo's settings.

locals {
  # The immutable form (numeric owner and repo IDs), which this repo uses.
  # Read it with: gh api repos/OliverJ-io/poke/actions/oidc/customization/sub
  poke_oidc_subject = "repo:OliverJ-io@106927555/poke@1473888735:environment:downloads"
  poke_prefix       = "poke/"
}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "poke_publish_assume" {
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
      values   = [local.poke_oidc_subject]
    }
  }
}

resource "aws_iam_role" "poke_publish" {
  name                 = "poke-publish"
  description          = "Assumed by OliverJ-io/poke GitHub Actions to publish iOS builds to dl.oliverj.io/poke/."
  assume_role_policy   = data.aws_iam_policy_document.poke_publish_assume.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "poke_publish" {
  statement {
    sid       = "ListPokePrefix"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.downloads.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${local.poke_prefix}*"]
    }
  }

  # ListBucket above is limited to poke/, so HeadObject on a missing key
  # returns 403, not 404. To check that a build's name is free before
  # uploading, list it instead: list-objects-v2 --prefix poke/builds/<name>.
  # No delete: builds are kept.
  statement {
    sid       = "ReadWritePokeObjects"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.downloads.arn}/${local.poke_prefix}*"]
  }

  statement {
    sid       = "InvalidateCache"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = [aws_cloudfront_distribution.downloads.arn]
  }
}

resource "aws_iam_role_policy" "poke_publish" {
  name   = "publish"
  role   = aws_iam_role.poke_publish.id
  policy = data.aws_iam_policy_document.poke_publish.json
}

output "poke_publish_role_arn" {
  value = aws_iam_role.poke_publish.arn
}
