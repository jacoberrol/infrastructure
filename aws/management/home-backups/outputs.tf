# What to enter in HA's AWS S3 integration (besides the access key).

output "bucket" {
  value = aws_s3_bucket.backups.id
}

output "region" {
  value = data.aws_region.current.region
}

output "endpoint_url" {
  value = "https://s3.${data.aws_region.current.region}.amazonaws.com/"
}

output "iam_user" {
  value = aws_iam_user.ha.name
}
