terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    external = {
      source  = "hashicorp/external"
      version = "~> 2.3"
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
}

# The zone files in zones/ are the source of truth. zone2json.py parses each
# one (needs Python 3 with the packages in requirements.txt) and fails the
# plan if a file does not parse.
data "external" "zone" {
  for_each = local.zones

  program = [
    "python3",
    "${path.module}/zone2json.py",
    "${path.module}/zones/${each.value.name}.zone",
    each.value.name,
  ]
}

locals {
  # One map keyed by "<zone> <name> <TYPE>".
  records = merge([
    for zone_key, zone in local.zones : {
      for key, record in jsondecode(data.external.zone[zone_key].result.records) :
      "${zone.name} ${key}" => {
        zone_id = zone.id
        fqdn    = split(" ", key)[0] == "@" ? zone.name : "${split(" ", key)[0]}.${zone.name}"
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
