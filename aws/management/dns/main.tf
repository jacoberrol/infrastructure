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
    key          = "aws/management/dns/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# This stack is applied by the terraform-apply-dns role, which can only change
# records in the zones below. Keep it to aws_route53_record resources: anything
# else will fail to apply. The zones themselves are not managed here.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["220580890051"]
}

locals {
  zones = {
    oliverj_io      = { id = "Z3KSZF5UQKXK56", name = "oliverj.io" }
    oliverj_network = { id = "Z07934493FDLZPNLCLMJ", name = "oliverj.network" }
  }

  # Flatten the per-zone maps from records_*.tf into one map keyed by
  # "<zone> <name> <TYPE>".
  records = merge([
    for zone_key, zone_records in {
      oliverj_io      = local.oliverj_io
      oliverj_network = local.oliverj_network
      } : {
      for key, record in zone_records :
      "${local.zones[zone_key].name} ${key}" => {
        zone_id = local.zones[zone_key].id
        fqdn = (
          split(" ", key)[0] == "@"
          ? local.zones[zone_key].name
          : "${split(" ", key)[0]}.${local.zones[zone_key].name}"
        )
        type    = split(" ", key)[1]
        ttl     = record.ttl
        records = record.records
      }
    }
  ]...)
}

resource "aws_route53_record" "this" {
  for_each = local.records

  zone_id = each.value.zone_id
  name    = each.value.fqdn
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}
