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
