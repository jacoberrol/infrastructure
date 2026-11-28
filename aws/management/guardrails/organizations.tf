# Trusted access the org trail and the org analyzer need. The consoles turn
# these on for you; the APIs Terraform uses do not. IAM Identity Center
# (sso.amazonaws.com) is already enabled and stays unmanaged here.

resource "aws_organizations_aws_service_access" "cloudtrail" {
  service_principal = "cloudtrail.amazonaws.com"
}

resource "aws_organizations_aws_service_access" "access_analyzer" {
  service_principal = "access-analyzer.amazonaws.com"
}
