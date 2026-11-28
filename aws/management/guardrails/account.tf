# Account-wide S3 public access block (jake-ml-lab only, for now) and EBS
# encryption by default in both accounts.

# Management account: deferred. oliverj.io and oliverjohnson (us-west-2) are
# deliberately public website buckets, and this block would cut them off.
# Turn it on once their fate is decided.
#
# resource "aws_s3_account_public_access_block" "management" {
#   block_public_acls       = true
#   block_public_policy     = true
#   ignore_public_acls      = true
#   restrict_public_buckets = true
# }

resource "aws_s3_account_public_access_block" "ml_lab" {
  provider = aws.ml_lab

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Every region enabled for the account. Uses the account's default aws/ebs
# key, so nothing else changes for launches.
data "aws_regions" "management" {}

data "aws_regions" "ml_lab" {
  provider = aws.ml_lab
}

resource "aws_ebs_encryption_by_default" "management" {
  for_each = data.aws_regions.management.names

  region  = each.key
  enabled = true
}

resource "aws_ebs_encryption_by_default" "ml_lab" {
  provider = aws.ml_lab
  for_each = data.aws_regions.ml_lab.names

  region  = each.key
  enabled = true
}

# External-access analyzer with the whole organization as the zone of trust.
resource "aws_accessanalyzer_analyzer" "org" {
  analyzer_name = "org-external-access"
  type          = "ORGANIZATION"

  depends_on = [aws_organizations_aws_service_access.access_analyzer]
}
