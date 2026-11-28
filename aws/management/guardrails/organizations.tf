# Trusted access the org trail and the org analyzer need. The consoles turn
# these on for you; the APIs Terraform uses do not. IAM Identity Center
# (sso.amazonaws.com) is already enabled and stays unmanaged here.

resource "aws_organizations_aws_service_access" "cloudtrail" {
  service_principal = "cloudtrail.amazonaws.com"
}

resource "aws_organizations_aws_service_access" "access_analyzer" {
  service_principal = "access-analyzer.amazonaws.com"
}

# Centralized root access: lets the management account delete member-account
# root credentials and run a short, task-limited root session in a member
# account (sts:AssumeRoot) when a root-only fix is needed. Break glass for
# member accounts is then the management account, not a per-account root login.
resource "aws_organizations_aws_service_access" "iam" {
  service_principal = "iam.amazonaws.com"
}

resource "aws_iam_organizations_features" "root_access" {
  enabled_features = [
    "RootCredentialsManagement",
    "RootSessions",
  ]

  depends_on = [aws_organizations_aws_service_access.iam]
}
