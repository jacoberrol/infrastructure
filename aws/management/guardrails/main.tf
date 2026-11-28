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
    key          = "aws/management/guardrails/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Account and organization guardrails: an org-wide CloudTrail trail, S3 public
# access blocks, EBS encryption by default, IAM Access Analyzer, registrar
# transfer locks and the management account's budget.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "guardrails"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

# For resources that existed before Terraform (the budget and the domains).
# No default tags, so adopting them does not also retag them.
provider "aws" {
  alias               = "adopted"
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]
}

# jake-ml-lab. Applies go through OrganizationAccountAccessRole; CI plans
# override this with the read-only terraform-plan role (see aws/bootstrap).
variable "assume_role_arn" {
  description = "Role in jake-ml-lab that Terraform assumes from the management account. CI plans override this with the read-only role."
  type        = string
  default     = "arn:aws:iam::141353495183:role/OrganizationAccountAccessRole"
}

provider "aws" {
  alias               = "ml_lab"
  region              = "us-east-1"
  allowed_account_ids = ["141353495183"]

  assume_role {
    role_arn = var.assume_role_arn
  }

  default_tags {
    tags = {
      managed-by = "terraform"
      project    = "guardrails"
      repo       = "jacoberrol/infrastructure"
    }
  }
}

variable "alert_email" {
  description = "Address the management budget notifies. No default: this repo is public. CI sets TF_VAR_alert_email from a secret."
  type        = string
  sensitive   = true
}

data "aws_caller_identity" "current" {}

data "aws_organizations_organization" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  org_id     = data.aws_organizations_organization.current.id
}
