# The IAM user HA's AWS S3 integration signs in as.
#
# No aws_iam_access_key here: Terraform would keep the secret in state.
# Create the key by hand after apply:
#
#   aws iam create-access-key --user-name home-assistant-backups
#
# and paste it into HA (Settings > Devices & services > Add integration >
# AWS S3). To rotate, create a second key, update HA, then delete the old one.

resource "aws_iam_user" "ha" {
  name = local.ha_user
}

# Exactly what the integration calls, on this bucket only:
#   head_bucket, list_objects_v2         -> s3:ListBucket
#   get_object                           -> s3:GetObject
#   put_object, create_multipart_upload,
#   upload_part, complete_multipart_upload -> s3:PutObject
#   delete_object                        -> s3:DeleteObject
#   abort_multipart_upload               -> s3:AbortMultipartUpload
# No version-level actions, so the key can't reach or purge old versions.
data "aws_iam_policy_document" "ha" {
  statement {
    sid       = "ListBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.backups.arn]
  }

  statement {
    sid = "ReadWriteBackups"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${aws_s3_bucket.backups.arn}/*"]
  }
}

resource "aws_iam_user_policy" "ha" {
  name   = "home-assistant-backups"
  user   = aws_iam_user.ha.name
  policy = data.aws_iam_policy_document.ha.json
}

# Nothing else attached to the user.
resource "aws_iam_user_policy_attachments_exclusive" "ha" {
  user_name   = aws_iam_user.ha.name
  policy_arns = []
}
