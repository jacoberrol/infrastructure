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
    key          = "aws/management/game/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Storage for the voxel game (jacoberrol/game). The game server itself runs on
# an exe.dev VM, not in AWS.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "game"
      repo       = "jacoberrol/infrastructure"
    }
  }
}
