# Each block below mirrors what the bucket already has. Settings a bucket
# doesn't have (versioning, lifecycle, CORS, logging, public access block,
# ownership controls) are deliberately left out rather than added.

# ---------------------------------------------------------------------------
# oliverj.io -- the old, pre-CloudFront copy of the site (its CodePipeline
# deployer is gone).
# ---------------------------------------------------------------------------

import {
  to = aws_s3_bucket.oliverj_io
  id = "oliverj.io"
}

resource "aws_s3_bucket" "oliverj_io" {
  bucket = "oliverj.io"

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.oliverj_io
  id = "oliverj.io"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "oliverj_io" {
  bucket = aws_s3_bucket.oliverj_io.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled       = false
    blocked_encryption_types = ["SSE-C"]
  }
}

# Made private 2026-11-28 pending deletion (reminder set for 2026-12-28):
# public-read policy and website hosting removed, public access blocked.
resource "aws_s3_bucket_public_access_block" "oliverj_io" {
  bucket = aws_s3_bucket.oliverj_io.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------------------------
# oliverjohnson -- a 2016 one-page site, deleted 2026-11-28. Dropped from
# state here (it isn't empty, so Terraform can't destroy it) and then
# deleted by hand.
# ---------------------------------------------------------------------------

removed {
  from = aws_s3_bucket.oliverjohnson

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_s3_bucket_server_side_encryption_configuration.oliverjohnson

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_s3_bucket_policy.oliverjohnson

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_s3_bucket_website_configuration.oliverjohnson

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_s3_bucket_acl.oliverjohnson

  lifecycle {
    destroy = false
  }
}

# ---------------------------------------------------------------------------
# codepipeline-us-west-2-988370356603 -- artifact store for the deleted
# oliverj.io CodePipeline. Private; its policy only denies unencrypted
# uploads and non-TLS access.
# ---------------------------------------------------------------------------

import {
  to = aws_s3_bucket.codepipeline_artifacts
  id = "codepipeline-us-west-2-988370356603"
}

resource "aws_s3_bucket" "codepipeline_artifacts" {
  bucket = "codepipeline-us-west-2-988370356603"

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.codepipeline_artifacts
  id = "codepipeline-us-west-2-988370356603"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "codepipeline_artifacts" {
  bucket = aws_s3_bucket.codepipeline_artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled       = false
    blocked_encryption_types = ["SSE-C"]
  }
}

import {
  to = aws_s3_bucket_policy.codepipeline_artifacts
  id = "codepipeline-us-west-2-988370356603"
}

resource "aws_s3_bucket_policy" "codepipeline_artifacts" {
  bucket = aws_s3_bucket.codepipeline_artifacts.id

  policy = jsonencode({
    Version = "2012-10-17"
    Id      = "SSEAndSSLPolicy"
    Statement = [
      {
        Sid       = "DenyUnEncryptedObjectUploads"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "arn:aws:s3:::codepipeline-us-west-2-988370356603/*"
        Condition = {
          StringNotEquals = { "s3:x-amz-server-side-encryption" = "aws:kms" }
        }
      },
      {
        Sid       = "DenyInsecureConnections"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = "arn:aws:s3:::codepipeline-us-west-2-988370356603/*"
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
    ]
  })
}
