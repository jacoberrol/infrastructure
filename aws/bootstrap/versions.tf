terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # First apply runs with local state (the bucket doesn't exist yet).
  # Then uncomment this block and run `terraform init -migrate-state`.
  #
  # backend "s3" {
  #   bucket       = "tfstate-220580890051-us-east-1"
  #   key          = "aws/bootstrap/terraform.tfstate"
  #   region       = "us-east-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = "us-east-1"

  # Guard against applying to the wrong account.
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "bootstrap"
      repo       = var.github_repo
    }
  }
}
