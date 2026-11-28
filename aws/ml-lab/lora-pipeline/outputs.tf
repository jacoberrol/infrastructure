output "artifact_bucket" {
  value = aws_s3_bucket.artifacts.id
}

output "kms_key_arn" {
  value = aws_kms_key.artifacts.arn
}

output "modal_role_arn" {
  description = "Role Modal functions assume via OIDC; pass to pipeline code"
  value       = aws_iam_role.modal_pipeline.arn
}
