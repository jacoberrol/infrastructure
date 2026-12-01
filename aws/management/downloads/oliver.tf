# Oliver's write access to the downloads bucket, attached to his group
# (managed in aws/management/iam). His group's require-mfa policy still
# applies, so these work only in an MFA session.

data "aws_iam_policy_document" "oliver_downloads" {
  statement {
    sid       = "ListBucket"
    actions   = ["s3:ListBucket", "s3:ListBucketVersions", "s3:ListBucketMultipartUploads"]
    resources = [aws_s3_bucket.downloads.arn]
  }

  statement {
    sid = "ReadWriteObjects"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:GetObjectAttributes",
      "s3:GetObjectTagging",
      "s3:PutObject",
      "s3:PutObjectTagging",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${aws_s3_bucket.downloads.arn}/*"]
  }

  # Lets him push a replaced file out right away instead of waiting for the
  # cache to expire.
  statement {
    sid       = "InvalidateCache"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation", "cloudfront:ListInvalidations"]
    resources = [aws_cloudfront_distribution.downloads.arn]
  }
}

resource "aws_iam_group_policy" "oliver_downloads" {
  name   = "downloads"
  group  = local.oliver_group
  policy = data.aws_iam_policy_document.oliver_downloads.json
}
