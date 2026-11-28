# Each block below mirrors what the bucket already has. Settings a bucket
# doesn't have (versioning, lifecycle, CORS, logging, public access block,
# ownership controls) are deliberately left out rather than added.

# ---------------------------------------------------------------------------
# oliverj.io -- the old, pre-CloudFront copy of the site (its CodePipeline
# deployer is gone). Public-read bucket policy plus static-website hosting.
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

import {
  to = aws_s3_bucket_policy.oliverj_io
  id = "oliverj.io"
}

resource "aws_s3_bucket_policy" "oliverj_io" {
  bucket = aws_s3_bucket.oliverj_io.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AddPerm"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::oliverj.io/*"
    }]
  })
}

import {
  to = aws_s3_bucket_website_configuration.oliverj_io
  id = "oliverj.io"
}

resource "aws_s3_bucket_website_configuration" "oliverj_io" {
  bucket = aws_s3_bucket.oliverj_io.id

  index_document {
    suffix = "index.html"
  }
}

# ---------------------------------------------------------------------------
# oliverjohnson -- a 2016 one-page site (index.html + one photo). Public-read
# bucket policy, static-website hosting, and a legacy ACL that also lets
# everyone read the ACL itself.
# ---------------------------------------------------------------------------

import {
  to = aws_s3_bucket.oliverjohnson
  id = "oliverjohnson"
}

resource "aws_s3_bucket" "oliverjohnson" {
  bucket = "oliverjohnson"

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.oliverjohnson
  id = "oliverjohnson"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "oliverjohnson" {
  bucket = aws_s3_bucket.oliverjohnson.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled       = false
    blocked_encryption_types = ["SSE-C"]
  }
}

import {
  to = aws_s3_bucket_policy.oliverjohnson
  id = "oliverjohnson"
}

resource "aws_s3_bucket_policy" "oliverjohnson" {
  bucket = aws_s3_bucket.oliverjohnson.id

  policy = jsonencode({
    Version = "2012-10-17"
    Id      = "Policy1463280133619"
    Statement = [{
      Sid       = "Stmt1463280130312"
      Effect    = "Allow"
      Principal = { AWS = "*" }
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::oliverjohnson/*"
    }]
  })
}

import {
  to = aws_s3_bucket_website_configuration.oliverjohnson
  id = "oliverjohnson"
}

resource "aws_s3_bucket_website_configuration" "oliverjohnson" {
  bucket = aws_s3_bucket.oliverjohnson.id

  index_document {
    suffix = "index.html"
  }
}

# Non-default ACL: the owner's permissions are granted one by one rather than
# as FULL_CONTROL, and AllUsers has READ_ACP. Recorded exactly as found.
import {
  to = aws_s3_bucket_acl.oliverjohnson
  id = "oliverjohnson"
}

resource "aws_s3_bucket_acl" "oliverjohnson" {
  bucket = aws_s3_bucket.oliverjohnson.id

  access_control_policy {
    owner {
      id = data.aws_canonical_user_id.current.id
    }

    dynamic "grant" {
      for_each = toset(["READ", "WRITE", "READ_ACP", "WRITE_ACP"])
      content {
        permission = grant.value
        grantee {
          type = "CanonicalUser"
          id   = data.aws_canonical_user_id.current.id
        }
      }
    }

    grant {
      permission = "READ_ACP"
      grantee {
        type = "Group"
        uri  = "http://acs.amazonaws.com/groups/global/AllUsers"
      }
    }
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
