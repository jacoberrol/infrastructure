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
    key          = "aws/management/storage/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Hand-made S3 buckets in the management account, imported as-is so they are
# tracked. Every bucket here lives in us-west-2, so the provider does too
# (state stays in the us-east-1 tfstate bucket above).
#
# Not here: the live oliverj.io site bucket (oliverj-site-sitebucket-...),
# which belongs to the oliverj-site CloudFormation stack, and the tfstate
# bucket, which belongs to aws/bootstrap.
provider "aws" {
  region              = "us-west-2"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "storage"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

data "aws_canonical_user_id" "current" {}
