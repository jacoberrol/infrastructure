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
    key          = "aws/management/iam/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# IAM users, groups and hand-made roles in the management account.
# CI roles live in aws/bootstrap; the website's deploy role belongs to the
# oliverj-site CloudFormation stack.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "iam"
      repo       = "jacoberrol/infrastructure"
    }
  }
}
