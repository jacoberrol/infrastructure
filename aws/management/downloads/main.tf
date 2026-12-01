terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-220580890051-us-east-1"
    key          = "aws/management/downloads/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Public file downloads for Oliver (compiled binaries) at https://dl.oliverj.io/.
#
# The bucket is private. CloudFront reads it through origin access control and
# serves it to everyone, so the files are public without a public bucket
# policy, and the account-wide S3 public access block can stay on.
#
# Oliver uploads, replaces and deletes files in the console (MFA required, as
# for everything else he does), and can invalidate the CloudFront cache after
# replacing a file.
provider "aws" {
  region              = "us-east-1" # CloudFront certificates must be in us-east-1
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "downloads"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

locals {
  domain       = "dl.oliverj.io"
  zone_id      = "Z3KSZF5UQKXK56" # oliverj.io
  bucket_name  = "oliverj-downloads"
  oliver_group = "OliverAwsAccess" # managed in aws/management/iam
}
