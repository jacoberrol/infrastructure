variable "github_repo" {
  description = "GitHub repository that runs Terraform in CI, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[^/]+/[^/]+$", var.github_repo))
    error_message = "Must be in owner/name form."
  }
}

variable "apply_environment" {
  description = "GitHub Actions environment that gates terraform apply. Configure it with required reviewers."
  type        = string
  default     = "production"
}

variable "github_oidc_subject_prefix" {
  description = "Prefix of the OIDC `sub` claim GitHub issues for this repository. Repositories created since 2026 use the immutable form with numeric owner and repo IDs; read it from `gh api repos/OWNER/REPO/actions/oidc/customization/sub`."
  type        = string

  validation {
    condition     = startswith(var.github_oidc_subject_prefix, "repo:")
    error_message = "Must start with \"repo:\"."
  }
}
