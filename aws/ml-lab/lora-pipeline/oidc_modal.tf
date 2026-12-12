# Modal is registered as an OIDC identity provider; training/eval functions
# exchange MODAL_IDENTITY_TOKEN for short-lived AWS credentials via
# sts:AssumeRoleWithWebIdentity. No static keys anywhere.

resource "aws_iam_openid_connect_provider" "modal" {
  url            = "https://oidc.modal.com"
  client_id_list = ["oidc.modal.com"]
  # thumbprint_list deliberately omitted: AWS validates oidc.modal.com against
  # its own trusted root CAs and populates the thumbprint itself. Pinning it
  # here caused false drift every time Modal rotated its certificate.
}

resource "aws_iam_role" "modal_pipeline" {
  name = "modal-lora-pipeline"
  # training/eval jobs can run for hours; allow sessions up to 4h
  # (callers request DurationSeconds=14400, falling back to 1h default)
  max_session_duration = 14400

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "ModalWorkspaceOIDC"
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.modal.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "oidc.modal.com:aud" = "oidc.modal.com"
        }
        StringLike = {
          "oidc.modal.com:sub" = "modal:workspace_id:${var.modal_workspace_id}:environment_name:${var.modal_environment}:*"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "modal_pipeline_s3" {
  name = "artifact-bucket-rw"
  role = aws_iam_role.modal_pipeline.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "BucketList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = aws_s3_bucket.artifacts.arn
      },
      {
        Sid    = "ObjectRW"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:AbortMultipartUpload",
          "s3:ListMultipartUploadParts",
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      {
        Sid    = "KmsForBucket"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
        ]
        Resource = aws_kms_key.artifacts.arn
      },
    ]
  })
}
