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
    key          = "aws/management/home-backups/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Off-site backups for Home Assistant (home/), through HA's built-in AWS S3
# backup integration.
#
# HA schedules the backups, prunes them ("keep the last N"), and encrypts
# them with its own backup key before upload, so nothing runs on the AWS
# side. The bucket is versioned so a leaked HA key can't destroy backups
# outright: a delete only hides the object, and the hidden version stays
# recoverable for a while (see the lifecycle locals below).
#
# HA can only use static access keys, so it gets an IAM user scoped to this
# one bucket. The key itself is created by hand, outside Terraform, so the
# secret never lands in state.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "home-backups"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

data "aws_region" "current" {}

locals {
  # Account ID and region in the name, like the tfstate bucket, so it can't
  # collide with someone else's bucket.
  bucket_name = "ha-backups-220580890051-us-east-1"
  ha_user     = "home-assistant-backups"

  # Lifecycle, in days.
  #
  # Uploads HA started but never finished (e.g. it restarted mid-upload).
  abort_multipart_days = 7
  # How long a backup HA deleted or overwrote stays recoverable.
  noncurrent_version_days = 30
  # Backstop: HA's retention should prune long before this. If it ever stops
  # (integration removed, HA offline), old backups still age out instead of
  # piling up. Keep it well above HA's retention setting.
  current_version_days = 90
}
